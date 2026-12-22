# DashToolsWeb.exe : fenêtre navigateur basée sur le moteur Internet Explorer.
#
# Toujours en 32 bits : les plugins ActiveX des vieilles caméras n'existent
# presque jamais en 64 bits et ne se chargent pas dans dashtools.exe (x64).
# Compilé avec le csc de .NET Framework 4, présent dans Windows 10 et 11.
file(TO_CMAKE_PATH "$ENV{WINDIR}" WINDOWS_DIR)
set(CSC "${WINDOWS_DIR}/Microsoft.NET/Framework/v4.0.30319/csc.exe")
if(NOT EXISTS "${CSC}")
  message(FATAL_ERROR "csc.exe (.NET Framework 4) introuvable : ${CSC}")
endif()

set(WEB_IE_EXE "${CMAKE_CURRENT_BINARY_DIR}/DashToolsWeb.exe")
set(WEB_IE_ICON "${CMAKE_SOURCE_DIR}/runner/resources/app_icon.ico")
set(WEB_IE_SOURCES
  "${CMAKE_CURRENT_SOURCE_DIR}/Program.cs"
  "${CMAKE_CURRENT_SOURCE_DIR}/BrowserForm.cs"
  "${CMAKE_CURRENT_SOURCE_DIR}/IeBrowser.cs"
  "${CMAKE_CURRENT_SOURCE_DIR}/LocalAddress.cs"
)

add_custom_command(
  OUTPUT "${WEB_IE_EXE}"
  COMMAND "${CSC}" /nologo /target:winexe /platform:x86 /optimize+ /warnaserror+ /codepage:65001
    "/win32icon:${WEB_IE_ICON}"
    "/win32manifest:${CMAKE_CURRENT_SOURCE_DIR}/app.manifest"
    /r:System.dll /r:System.Drawing.dll /r:System.Windows.Forms.dll
    "/out:${WEB_IE_EXE}"
    ${WEB_IE_SOURCES}
  DEPENDS ${WEB_IE_SOURCES} "${WEB_IE_ICON}" "${CMAKE_CURRENT_SOURCE_DIR}/app.manifest"
  VERBATIM
)
add_custom_target(dashtools_web ALL DEPENDS "${WEB_IE_EXE}")
