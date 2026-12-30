import { describe, expect, it } from 'vitest';
import { redactText, buildRedactedAuditPayload } from '../electron/ai/privacyRedactor';
import { createWindowsDemoSnapshot } from '../electron/demo/windowsDemoSnapshot';
import { generateInterventionsFromSnapshot, exportAuditMarkdownReport } from '../electron/remediation/remediationEngine';
import { createClaudeWindowsPreviewPlan } from '../electron/probes/appArtifactDiscovery';
import { isProtectedWindowsPath } from '../electron/probes/diskSpaceScanner';
import { compareSemVer, computeReminderTier, parseGitHubReleaseForWindows } from '../electron/updates/appUpdater';
import { parseMarkdownBlocks } from '../src/components/common/MarkdownView';

describe('MO-Clean Windows Core Parity & Guardrails', () => {
  it('PrivacyRedactor strips Windows user paths, hostnames, IPs, emails & SIDs', () => {
    const raw =
      'C:\\Users\\Alice\\AppData\\Local\\Temp host=ALIENWARE-M17R4 email=alice@example.com ip=192.168.1.88 local=127.0.0.1 sid=S-1-5-21-123456-7890-1111-1001 secret=ProjectX';
    const clean = redactText(raw, {
      userName: 'Alice',
      hostName: 'ALIENWARE-M17R4',
      customTerms: ['ProjectX'],
    });
    expect(clean).not.toContain('Alice');
    expect(clean).not.toContain('ALIENWARE-M17R4');
    expect(clean).not.toContain('alice@example.com');
    expect(clean).not.toContain('192.168.1.88');
    expect(clean).toContain('127.0.0.1');
    expect(clean).toContain('<WIN_SID>');
    expect(clean).toContain('<REDACTED>');
  });

  it('locks C:\\ProgramData\\Package Cache as read-only and blocks protected Windows system paths', () => {
    const snap = createWindowsDemoSnapshot({
      isDeveloper: true,
      isCreativeEditor: true,
      isHeavyGamer: true,
      usesRemoteControlOrProxy: true,
      suppressNormalBackgroundAlerts: false,
    });
    const interventions = generateInterventionsFromSnapshot(snap);
    const pkgCache = interventions.find((i) => i.targetPathOrName.includes('Package Cache'));
    expect(pkgCache).toBeDefined();
    expect(pkgCache?.isLockedReadOnly).toBe(true);
    expect(pkgCache?.selected).toBe(false);

    expect(isProtectedWindowsPath('C:\\Windows\\System32')).toBe(true);
    expect(isProtectedWindowsPath('C:\\ProgramData\\Package Cache')).toBe(true);
    expect(isProtectedWindowsPath('C:\\Users\\Alice\\AppData\\Local\\npm-cache')).toBe(false);
  });

  it('Claude Suite Windows plan protects third-party Cline and CherryStudio', () => {
    const plan = createClaudeWindowsPreviewPlan();
    expect(plan.artifacts.some((a) => a.path.includes('Claude-3p'))).toBe(true);
    expect(plan.protectedThirdParty.some((p) => p.name.includes('Cline'))).toBe(true);
    expect(plan.protectedThirdParty.some((p) => p.name.includes('CherryStudio'))).toBe(true);
  });

  it('exports Markdown audit report with Mermaid causal diagram and redacted JSON', () => {
    const snap = createWindowsDemoSnapshot({
      isDeveloper: true,
      isCreativeEditor: true,
      isHeavyGamer: true,
      usesRemoteControlOrProxy: true,
      suppressNormalBackgroundAlerts: false,
    });
    const interventions = generateInterventionsFromSnapshot(snap);
    const md = exportAuditMarkdownReport(snap, interventions, null);
    expect(md).toContain('```mermaid');
    expect(md).toContain('MO-Clean（摩可灵）Windows 11');
    const redactedJson = buildRedactedAuditPayload(snap);
    expect(redactedJson).not.toContain('ALIENWARE-M17R4');
  });

  it('parses CJK-adjacent Markdown and matches Windows GitHub Release assets + SemVer', () => {
    const blocks = parseMarkdownBlocks('### ✨ 新增功能\n1. **这是什么**：支持 `Windows 11`\n> 引用块\n| A | B |\n|---|---|\n| 1 | 2 |');
    expect(blocks.map((b) => b.type)).toEqual(['heading', 'ordered', 'blockquote', 'table']);

    expect(compareSemVer('1.5.0', '1.4.0')).toBeGreaterThan(0);
    expect(compareSemVer('1.5.0', '1.5.0-beta.1')).toBeGreaterThan(0);
    expect(computeReminderTier(1, '1.5.0', '')).toBe('tier1Highlight');
    expect(computeReminderTier(2, '1.5.0', '')).toBe('tier2Bubble');
    expect(computeReminderTier(2, '1.5.0', '1.5.0')).toBe('tier1Highlight');

    const parsed = parseGitHubReleaseForWindows({
      tag_name: 'v1.5.0',
      name: 'MO-Clean v1.5.0',
      body: 'Release notes',
      assets: [
        { name: 'MO-Clean-1.5.0-arm64.dmg', browser_download_url: 'https://example.com/mac.dmg', size: 22000000 },
        {
          name: 'MO-Clean-1.5.0-win-x64-setup.exe',
          browser_download_url: 'https://example.com/win.exe',
          size: 84000000,
          digest: 'sha256:abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789',
        },
      ],
    });
    expect(parsed?.installerAssetName).toBe('MO-Clean-1.5.0-win-x64-setup.exe');
    expect(parsed?.expectedSha256).toBe('abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789');
  });
});
