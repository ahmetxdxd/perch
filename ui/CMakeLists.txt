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
    src/actions.h
    src/agentcmd.h
    src/agentscan.h
    src/assistant.h
    src/battery.h
    src/bridge.h
    src/calendar.h
    src/clipboard.h
    src/cover.h
    src/dbusapi.h
    src/filetray.h
    src/focus.h
    src/google.h
    src/kwin.h
    src/lyrics.h
    src/mpris.h
    src/notes.h
    src/notifier.h
    src/radios.h
    src/sessionmodel.h
    src/settings.h
    src/sysinfo.h
    src/tray.h
    src/volume.h
    src/weather.h
    src/windowhelper.h
)
qt_add_qml_module(perch
    URI Perch
    VERSION 1.0
    QML_FILES
        qml/ActionEditor.qml
        qml/ActionMenu.qml
        qml/AgentChar.qml
        qml/AgentsPage.qml
        qml/AskCard.qml
        qml/AskPage.qml
        qml/Chips.qml
        qml/Backdrop.qml
        qml/CalendarPage.qml
        qml/ClockWidget.qml
        qml/ColorRow.qml
        qml/CoverArt.qml
        qml/Effects.qml
        qml/EqBars.qml
        qml/Field.qml
        qml/FocusPage.qml
        qml/HomePage.qml
        qml/HomeWidget.qml
        qml/Icon.qml
        qml/LyricLine.qml
        qml/LyricsView.qml
        qml/MonthGrid.qml
        qml/IconButton.qml
        qml/Main.qml
        qml/MediaPage.qml
        qml/PixelText.qml
        qml/ReorderRow.qml
        qml/SettingsPage.qml
        qml/SettingsWindow.qml
        qml/Slider.qml
        qml/StateAnim.qml
        qml/Strings.qml
        qml/SystemPage.qml
        qml/SystemSummary.qml
        qml/TextButton.qml
        qml/Theme.qml
        qml/Toggle.qml
        qml/ToolsPage.qml
        qml/WeatherWidget.qml
)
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
            src/actions.h
            src/assistant.h
            src/calendar.h
            src/clipboard.h
            src/cover.h
            src/filetray.h
            src/focus.h
            src/google.h
            src/lyrics.h
            src/notes.h
            src/sessionmodel.h
            src/settings.h
            src/volume.h
            src/weather.h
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
