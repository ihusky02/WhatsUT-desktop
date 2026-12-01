cmake_minimum_required(VERSION 3.16)
project(whatsut VERSION 0.1.5 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

include(GNUInstallDirs)

find_package(Qt5 REQUIRED COMPONENTS
    Core
    Gui
    Widgets
    Network
    Qml
    Quick
    QuickControls2
)

add_executable(whatsut
    ui/main.cpp
    ui/ipc_bridge.h
    ui/ipc_bridge.cpp
    qml.qrc
)

target_link_libraries(whatsut PRIVATE
    Qt5::Core
    Qt5::Gui
    Qt5::Widgets
    Qt5::Network
    Qt5::Qml
    Qt5::Quick
    Qt5::QuickControls2
)

install(TARGETS whatsut RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES whatsut.desktop DESTINATION ${CMAKE_INSTALL_DATAROOTDIR}/applications)
install(FILES assets/logo.svg
    DESTINATION ${CMAKE_INSTALL_DATAROOTDIR}/icons/hicolor/scalable/apps
    RENAME whatsut.svg
)
install(FILES assets/whatsut-256.png
    DESTINATION ${CMAKE_INSTALL_DATAROOTDIR}/icons/hicolor/256x256/apps
    RENAME whatsut.png
)
install(FILES assets/whatsut-64.png
    DESTINATION ${CMAKE_INSTALL_DATAROOTDIR}/icons/hicolor/64x64/apps
    RENAME whatsut.png
)
