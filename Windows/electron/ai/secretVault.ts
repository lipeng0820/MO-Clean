import fs from 'node:fs/promises';
import path from 'node:path';
import crypto from 'node:crypto';
import os from 'node:os';

/**
 * Zero-Prompt Local Secret Vault for Windows 11 (Parity with macOS AES-256-GCM SecretVault)
 *
 * Uses Electron safeStorage (Windows DPAPI native user encryption) when available,
 * falling back to AES-256-GCM bound to local machine identity in headless/test runs.
 * Zero password dialogs on app launch or tab switches!
 */

interface SafeStorageLike {
  isEncryptionAvailable(): boolean;
  encryptString(plainText: string): Buffer;
  decryptString(encrypted: Buffer): string;
}

export class SecretVault {
  private readonly vaultFile: string;
  private readonly safeStorage?: SafeStorageLike;

  constructor(userDataDir: string, safeStorage?: SafeStorageLike) {
    this.vaultFile = path.join(userDataDir, '.api_keys.vault.json');
    this.safeStorage = safeStorage;
  }

  private deriveMachineKey(): Buffer {
    const seed = `mo-clean-win-vault-v1:${os.hostname()}:${os.userInfo().username}`;
    return crypto.createHash('sha256').update(seed).digest();
  }

  private encrypt(plain: string): { scheme: 'dpapi' | 'aes-gcm'; payload: string } {
    if (this.safeStorage && this.safeStorage.isEncryptionAvailable()) {
      const buf = this.safeStorage.encryptString(plain);
      return { scheme: 'dpapi', payload: buf.toString('base64') };
    }
    const key = this.deriveMachineKey();
    const iv = crypto.randomBytes(12);
    const cipher = crypto.createCipheriv('aes-256-gcm', key, iv);
    const enc = Buffer.concat([cipher.update(plain, 'utf8'), cipher.final()]);
    const tag = cipher.getAuthTag();
    return {
      scheme: 'aes-gcm',
      payload: Buffer.concat([iv, tag, enc]).toString('base64'),
    };
  }

  private decrypt(entry: { scheme: 'dpapi' | 'aes-gcm'; payload: string }): string {
    const buf = Buffer.from(entry.payload, 'base64');
    if (entry.scheme === 'dpapi' && this.safeStorage && this.safeStorage.isEncryptionAvailable()) {
      return this.safeStorage.decryptString(buf);
    }
    const key = this.deriveMachineKey();
    const iv = buf.subarray(0, 12);
    const tag = buf.subarray(12, 28);
    const ciphertext = buf.subarray(28);
    const decipher = crypto.createDecipheriv('aes-256-gcm', key, iv);
    decipher.setAuthTag(tag);
    return Buffer.concat([decipher.update(ciphertext), decipher.final()]).toString('utf8');
  }

  private async readMap(): Promise<Record<string, { scheme: 'dpapi' | 'aes-gcm'; payload: string }>> {
    try {
      const raw = await fs.readFile(this.vaultFile, 'utf8');
      return JSON.parse(raw);
    } catch {
      return {};
    }
  }

  async setSecret(providerKey: string, value: string): Promise<void> {
    const map = await this.readMap();
    if (!value.trim()) {
      delete map[providerKey];
    } else {
      map[providerKey] = this.encrypt(value.trim());
    }
    await fs.mkdir(path.dirname(this.vaultFile), { recursive: true });
    await fs.writeFile(this.vaultFile, JSON.stringify(map, null, 2), { encoding: 'utf8', mode: 0o600 });
  }

  async getSecret(providerKey: string): Promise<string | null> {
    const map = await this.readMap();
    const entry = map[providerKey];
    if (!entry) return null;
    try {
      return this.decrypt(entry);
    } catch {
      return null;
    }
  }

  async hasSecret(providerKey: string): Promise<boolean> {
    const val = await this.getSecret(providerKey);
    return Boolean(val && val.trim().length > 0);
  }
}
