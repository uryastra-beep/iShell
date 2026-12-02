cmake_minimum_required(VERSION 3.21)
project(ishell-textkit LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_AUTOMOC ON)
find_package(Qt6 REQUIRED COMPONENTS Core Gui Qml Quick)
qt_standard_project_setup(REQUIRES 6.5)
set(CMAKE_LIBRARY_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/qml)
qt_add_qml_module(ishelltextkit
    URI IShell.TextKit
    VERSION 1.0
    OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/qml/IShell/TextKit
    SOURCES textformatter.cpp textformatter.h)
target_link_libraries(ishelltextkit PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick)
