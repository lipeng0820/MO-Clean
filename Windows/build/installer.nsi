; =============================================================================
; MO-Clean（摩可灵）Windows 11 x64 Official NSIS Setup Installer
; - Strictly RequestExecutionLevel user (ZERO silent/forced UAC on install!)
; - Installs to $LOCALAPPDATA\Programs\MO-Clean (user customizable)
; - Creates Start Menu + Desktop shortcuts + HKCU Uninstall entry + Uninstall.exe
; - Works identically on macOS arm64 (Homebrew makensis) AND native Windows!
; =============================================================================

Unicode True
!include "MUI2.nsh"
!include "FileFunc.nsh"

!ifndef APP_VERSION
  !define APP_VERSION "1.5.0"
!endif
!ifndef SOURCE_DIR
  !define SOURCE_DIR "..\release\win-unpacked"
!endif
!ifndef OUT_FILE
  !define OUT_FILE "..\release\MO-Clean-1.5.0-win-x64-setup.exe"
!endif
!ifndef ICON_FILE
  !define ICON_FILE "icon.ico"
!endif

!define APP_NAME "MO-Clean"
!define APP_DISPLAY_NAME "MO-Clean（摩可灵）"
!define APP_PUBLISHER "MO Health Studio · EZmodel"
!define APP_URL "https://moe.900820.xyz"
!define APP_EXE "MO-Clean.exe"
!define UNINST_REG_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\MO-Clean"

Name "${APP_DISPLAY_NAME} ${APP_VERSION}"
OutFile "${OUT_FILE}"
InstallDir "$LOCALAPPDATA\Programs\MO-Clean"
InstallDirRegKey HKCU "${UNINST_REG_KEY}" "InstallLocation"
RequestExecutionLevel user

SetCompressor /SOLID lzma
SetCompressorDictSize 32

; --- Modern UI 2 Branding ---
!define MUI_ABORTWARNING
!define MUI_ICON "${ICON_FILE}"
!define MUI_UNICON "${ICON_FILE}"
!define MUI_FINISHPAGE_RUN "$INSTDIR\${APP_EXE}"
!define MUI_FINISHPAGE_RUN_TEXT "立即启动 MO-Clean（摩可灵）"
!define MUI_FINISHPAGE_LINK "访问官网 moe.900820.xyz"
!define MUI_FINISHPAGE_LINK_LOCATION "${APP_URL}"

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "SimpChinese"
!insertmacro MUI_LANGUAGE "English"

; --- Version Metadata ---
VIProductVersion "${APP_VERSION}.0"
VIAddVersionKey /LANG=${LANG_SIMPCHINESE} "ProductName" "MO-Clean"
VIAddVersionKey /LANG=${LANG_SIMPCHINESE} "CompanyName" "${APP_PUBLISHER}"
VIAddVersionKey /LANG=${LANG_SIMPCHINESE} "FileDescription" "MO-Clean Windows 11 Calm System Forensics & Cleaner Installer"
VIAddVersionKey /LANG=${LANG_SIMPCHINESE} "FileVersion" "${APP_VERSION}"
VIAddVersionKey /LANG=${LANG_SIMPCHINESE} "ProductVersion" "${APP_VERSION}"
VIAddVersionKey /LANG=${LANG_SIMPCHINESE} "LegalCopyright" "Copyright (c) 2026 EZmodel"

Section "MO-Clean Core" SecMain
  SectionIn RO
  SetShellVarContext current
  SetOutPath "$INSTDIR"

  ; Bundle full Electron win-unpacked tree + MO icon for shortcuts & Apps list
  File /r "${SOURCE_DIR}\*.*"
  File "${ICON_FILE}"

  ; Generate native Windows uninstaller
  WriteUninstaller "$INSTDIR\Uninstall.exe"

  ; Start Menu & Desktop Shortcuts (with MO icon.ico)
  CreateDirectory "$SMPROGRAMS\MO-Clean"
  CreateShortCut "$SMPROGRAMS\MO-Clean\MO-Clean.lnk" "$INSTDIR\${APP_EXE}" "" "$INSTDIR\icon.ico" 0
  CreateShortCut "$SMPROGRAMS\MO-Clean\Uninstall MO-Clean.lnk" "$INSTDIR\Uninstall.exe" "" "$INSTDIR\icon.ico" 0
  CreateShortCut "$DESKTOP\MO-Clean.lnk" "$INSTDIR\${APP_EXE}" "" "$INSTDIR\icon.ico" 0

  ; Estimate installed size for Windows Apps & Features
  ${GetSize} "$INSTDIR" "/S=0K" $0 $1 $2
  IntFmt $0 "0x%08X" $0

  ; Register in Windows Settings -> Installed Apps (HKCU, no Admin needed)
  WriteRegStr HKCU "${UNINST_REG_KEY}" "DisplayName" "${APP_DISPLAY_NAME}"
  WriteRegStr HKCU "${UNINST_REG_KEY}" "DisplayVersion" "${APP_VERSION}"
  WriteRegStr HKCU "${UNINST_REG_KEY}" "Publisher" "${APP_PUBLISHER}"
  WriteRegStr HKCU "${UNINST_REG_KEY}" "URLInfoAbout" "${APP_URL}"
  WriteRegStr HKCU "${UNINST_REG_KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNINST_REG_KEY}" "DisplayIcon" "$INSTDIR\icon.ico,0"
  WriteRegStr HKCU "${UNINST_REG_KEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKCU "${UNINST_REG_KEY}" "QuietUninstallString" '"$INSTDIR\Uninstall.exe" /S'
  WriteRegDWORD HKCU "${UNINST_REG_KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINST_REG_KEY}" "NoRepair" 1
  WriteRegDWORD HKCU "${UNINST_REG_KEY}" "EstimatedSize" "$0"
SectionEnd

Section "Uninstall"
  SetShellVarContext current

  ; Gracefully ask running MO-Clean to close before removing binaries
  nsExec::ExecToLog 'taskkill /IM "${APP_EXE}" /T /F'

  Delete "$DESKTOP\MO-Clean.lnk"
  RMDir /r "$SMPROGRAMS\MO-Clean"
  RMDir /r "$INSTDIR"

  DeleteRegKey HKCU "${UNINST_REG_KEY}"
SectionEnd
