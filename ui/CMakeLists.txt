cmake_minimum_required(VERSION 3.21)
project(perch VERSION 1.2.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Release)
endif()

find_package(Qt6 6.7 REQUIRED COMPONENTS Quick Qml Widgets Network DBus)
find_package(LayerShellQt REQUIRED)
find_package(KF6CalendarCore REQUIRED)
find_package(KF6WindowSystem QUIET)

qt_policy(SET QTP0001 NEW)
qt_policy(SET QTP0004 NEW)

qt_add_executable(perch
    src/main.cpp
    src/app.h
    src/cli.h
    src/agents/actions.h
    src/agents/agentcmd.h
    src/agents/agentscan.h
    src/agents/assistant.h
    src/agents/bridge.h
    src/agents/sessionmodel.h
    src/desktop/battery.h
    src/desktop/clipboard.h
    src/desktop/dbusapi.h
    src/desktop/filetray.h
    src/desktop/kwin.h
    src/desktop/notifier.h
    src/desktop/radios.h
    src/desktop/sysinfo.h
    src/desktop/tray.h
    src/desktop/volume.h
    src/desktop/windowhelper.h
    src/media/cover.h
    src/media/lyrics.h
    src/media/mpris.h
    src/settings.h
    src/time/calendar.h
    src/time/focus.h
    src/time/google.h
    src/time/notes.h
    src/time/weather.h
)
set(qml_files
    qml/Main.qml
    qml/Strings.qml
    qml/Theme.qml
    qml/controls/Chips.qml
    qml/controls/ColorRow.qml
    qml/controls/Field.qml
    qml/controls/Icon.qml
    qml/controls/IconButton.qml
    qml/controls/PixelText.qml
    qml/controls/ReorderRow.qml
    qml/controls/Slider.qml
    qml/controls/TextButton.qml
    qml/controls/Toggle.qml
    qml/island/AgentChar.qml
    qml/island/Backdrop.qml
    qml/island/ClockWidget.qml
    qml/island/ClosedIsland.qml
    qml/island/CoverArt.qml
    qml/island/Effects.qml
    qml/island/EqBars.qml
    qml/island/LyricLine.qml
    qml/island/PeekView.qml
    qml/island/StateAnim.qml
    qml/island/SystemSummary.qml
    qml/island/WeatherWidget.qml
    qml/pages/ActionMenu.qml
    qml/pages/AgentsPage.qml
    qml/pages/AskCard.qml
    qml/pages/AskPage.qml
    qml/pages/CalendarPage.qml
    qml/pages/FocusPage.qml
    qml/pages/HomePage.qml
    qml/pages/HomeWidget.qml
    qml/pages/LyricsView.qml
    qml/pages/MediaPage.qml
    qml/pages/MonthGrid.qml
    qml/pages/SystemPage.qml
    qml/pages/ToolsPage.qml
    qml/settings/ActionEditor.qml
    qml/settings/ActionsSection.qml
    qml/settings/AgentsSection.qml
    qml/settings/CalendarSection.qml
    qml/settings/CharacterSection.qml
    qml/settings/ChipSetting.qml
    qml/settings/ClockSection.qml
    qml/settings/ColorSetting.qml
    qml/settings/HomeSection.qml
    qml/settings/IslandSection.qml
    qml/settings/LookSection.qml
    qml/settings/MoreSection.qml
    qml/settings/MusicSection.qml
    qml/settings/NumberSetting.qml
    qml/settings/PagesSection.qml
    qml/settings/SettingHeading.qml
    qml/settings/SettingHint.qml
    qml/settings/SettingLabel.qml
    qml/settings/SettingsPage.qml
    qml/settings/SettingsWindow.qml
    qml/settings/SoundSetting.qml
    qml/settings/SwitchGrid.qml
    qml/settings/SwitchSetting.qml
)
# All types belong to one module, whatever folder they are in.
foreach(file IN LISTS qml_files)
    get_filename_component(name ${file} NAME)
    set_source_files_properties(${file} PROPERTIES QT_RESOURCE_ALIAS ${name})
endforeach()
set_source_files_properties(qml/Theme.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
qt_add_qml_module(perch URI Perch VERSION 1.0 QML_FILES ${qml_files})
target_include_directories(perch PRIVATE src)
target_compile_definitions(perch PRIVATE
    PERCH_VERSION="${PROJECT_VERSION}"
    QT_NO_CAST_FROM_BYTEARRAY
)
target_compile_options(perch PRIVATE -Wall -Wextra)
target_link_libraries(perch PRIVATE
    Qt6::Quick Qt6::Qml Qt6::Widgets Qt6::Network Qt6::DBus LayerShellQt::Interface KF6::CalendarCore)
if(KF6WindowSystem_FOUND)
    target_link_libraries(perch PRIVATE KF6::WindowSystem)
    target_compile_definitions(perch PRIVATE HAVE_KWINDOWSYSTEM)
endif()

install(TARGETS perch RUNTIME DESTINATION bin)

include(CTest)
if(BUILD_TESTING)
    find_package(Qt6 QUIET COMPONENTS Test)
    if(Qt6Test_FOUND)
        qt_add_executable(perch_tests
            tests/tests.cpp
            src/agents/actions.h
            src/agents/assistant.h
            src/agents/sessionmodel.h
            src/desktop/clipboard.h
            src/desktop/filetray.h
            src/desktop/volume.h
            src/media/cover.h
            src/media/lyrics.h
            src/settings.h
            src/time/calendar.h
            src/time/focus.h
            src/time/google.h
            src/time/notes.h
            src/time/weather.h
        )
        target_include_directories(perch_tests PRIVATE src)
        target_compile_definitions(perch_tests PRIVATE PERCH_VERSION="${PROJECT_VERSION}")
        target_compile_options(perch_tests PRIVATE -Wall -Wextra)
        target_link_libraries(perch_tests PRIVATE
            Qt6::Test Qt6::Quick Qt6::Qml Qt6::Widgets Qt6::Network Qt6::DBus KF6::CalendarCore)
        add_test(NAME perch_tests COMMAND perch_tests)
        set_tests_properties(perch_tests PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen")
    endif()
endif()
