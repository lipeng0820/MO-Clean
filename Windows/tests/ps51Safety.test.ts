import { describe, expect, it } from 'vitest';
import { validatePowerShell51Script } from '../electron/safeRunner';
import { STAGE1_BASELINE_SCRIPT, STAGE1_PERMISSION_SCRIPT, STAGE1_VSS_ADMIN_CHECK_SCRIPT } from '../electron/probes/baselineProbe';
import { STAGE2_LOGS_AND_WRITES_SCRIPT } from '../electron/probes/logAndWriteProbe';
import { STAGE3_STARTUP_OVERNIGHT_SCRIPT } from '../electron/probes/startupOvernightProbe';
import { STAGE4_HARDWARE_NETWORK_SCRIPT } from '../electron/probes/hardwareNetworkProbe';
import { STAGE5_ZOMBIE_JUNK_SCRIPT } from '../electron/probes/zombieJunkProbe';
import { CLAUDE_WINDOWS_SCAN_SCRIPT } from '../electron/probes/appArtifactDiscovery';
import { CHECK_DEPENDENCIES_SCRIPT } from '../electron/dependencies/dependencyService';
import { WINDOWS_IPHONE_SCAN_SCRIPT } from '../electron/iphone/iphoneWindowsService';
import { createWindowsDemoSnapshot } from '../electron/demo/windowsDemoSnapshot';
import { generateInterventionsFromSnapshot } from '../electron/remediation/remediationEngine';

describe('Windows PowerShell 5.1 Safe-Mode & Iron Laws Validator', () => {
  const readOnlyScripts: [string, string][] = [
    ['Stage 1 Permission', STAGE1_PERMISSION_SCRIPT],
    ['Stage 1 Baseline', STAGE1_BASELINE_SCRIPT],
    ['Stage 1 VSS Admin Read-Only', STAGE1_VSS_ADMIN_CHECK_SCRIPT],
    ['Stage 2 Logs & Writes', STAGE2_LOGS_AND_WRITES_SCRIPT],
    ['Stage 3 Startup & Overnight', STAGE3_STARTUP_OVERNIGHT_SCRIPT],
    ['Stage 4 Hardware & Network', STAGE4_HARDWARE_NETWORK_SCRIPT],
    ['Stage 5 Zombie Junk', STAGE5_ZOMBIE_JUNK_SCRIPT],
    ['Claude Windows Suite Scan', CLAUDE_WINDOWS_SCAN_SCRIPT],
    ['Dependencies Check', CHECK_DEPENDENCIES_SCRIPT],
    ['iPhone Windows Scan', WINDOWS_IPHONE_SCAN_SCRIPT],
  ];

  for (const [name, script] of readOnlyScripts) {
    it(`verifies read-only PS 5.1 compliance for: ${name}`, () => {
      const check = validatePowerShell51Script(script, false);
      expect(check.errors).toEqual([]);
      expect(check.valid).toBe(true);
    });
  }

  it('rejects PowerShell 7 && / || chain operators', () => {
    const res = validatePowerShell51Script('Get-Date && Write-Host ok', false);
    expect(res.valid).toBe(false);
    expect(res.errors[0]).toContain('PowerShell 5.1');
  });

  it('rejects silent UAC elevation (Start-Process -Verb RunAs)', () => {
    const res = validatePowerShell51Script("Start-Process powershell -Verb RunAs -ArgumentList '-Command whoami'", true);
    expect(res.valid).toBe(false);
    expect(res.errors[0]).toContain('Iron Law #1');
  });

  it('rejects mutating cmdlets in read-only audit scripts', () => {
    const res = validatePowerShell51Script('Remove-Item C:\\Temp\\foo', false);
    expect(res.valid).toBe(false);
    expect(res.errors[0]).toContain('mutating cmdlet');
  });

  it('verifies all generated remediation admin & non-admin scripts are valid PS 5.1 with zero silent UAC', () => {
    const snap = createWindowsDemoSnapshot({
      isDeveloper: true,
      isCreativeEditor: true,
      isHeavyGamer: true,
      usesRemoteControlOrProxy: true,
      suppressNormalBackgroundAlerts: false,
    });
    const interventions = generateInterventionsFromSnapshot(snap);
    expect(interventions.length).toBeGreaterThan(3);

    for (const item of interventions) {
      if (item.adminScript) {
        const res = validatePowerShell51Script(item.adminScript, true);
        expect(res.errors, `Admin script failed for ${item.id}`).toEqual([]);
        expect(res.valid).toBe(true);
      }
      if (item.nonAdminCommand) {
        const res = validatePowerShell51Script(item.nonAdminCommand, true);
        expect(res.errors, `Non-admin script failed for ${item.id}`).toEqual([]);
        expect(res.valid).toBe(true);
      }
    }
  });
});
