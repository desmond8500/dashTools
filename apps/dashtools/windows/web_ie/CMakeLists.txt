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

# Ce csc cherche « D:/dossier/a.cs » dans le dossier courant : il lui faut des « \ ».
set(WEB_IE_NATIVE_SOURCES)
foreach(source IN LISTS WEB_IE_SOURCES)
  file(TO_NATIVE_PATH "${source}" source)
  list(APPEND WEB_IE_NATIVE_SOURCES "${source}")
endforeach()
file(TO_NATIVE_PATH "${WEB_IE_EXE}" WEB_IE_NATIVE_EXE)
file(TO_NATIVE_PATH "${WEB_IE_ICON}" WEB_IE_NATIVE_ICON)
file(TO_NATIVE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/app.manifest" WEB_IE_NATIVE_MANIFEST)

add_custom_command(
  OUTPUT "${WEB_IE_EXE}"
  COMMAND "${CSC}" /nologo /target:winexe /platform:x86 /optimize+ /warnaserror+ /codepage:65001
    "/win32icon:${WEB_IE_NATIVE_ICON}"
    "/win32manifest:${WEB_IE_NATIVE_MANIFEST}"
    /r:System.dll /r:System.Drawing.dll /r:System.Windows.Forms.dll
    "/out:${WEB_IE_NATIVE_EXE}"
    ${WEB_IE_NATIVE_SOURCES}
  DEPENDS ${WEB_IE_SOURCES} "${WEB_IE_ICON}" "${CMAKE_CURRENT_SOURCE_DIR}/app.manifest"
  VERBATIM
)
add_custom_target(dashtools_web ALL DEPENDS "${WEB_IE_EXE}")
