cmake_minimum_required(VERSION 3.21)

project(dnd_tracker VERSION 2.0.3 LANGUAGES CXX)

include(GNUInstallDirs)
include(CTest)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

find_package(Qt6 6.8 REQUIRED COMPONENTS
    Core
    Gui
    Qml
    Quick
    QuickControls2
)

qt_standard_project_setup(REQUIRES 6.8)

set_source_files_properties(qml/Theme.qml PROPERTIES
    QT_QML_SINGLETON_TYPE TRUE
)

set(tracker_sources
    src/core/CharacterDocument.cpp
    src/core/CharacterDocument.h
    src/core/JsonUtils.cpp
    src/core/JsonUtils.h
    src/core/Storage.h
    src/core/FileUtils.h

    src/app/AppController.cpp
    src/app/AppController.h
    src/app/CharacterRepositoryModel.cpp
    src/app/CharacterRepositoryModel.h
    src/app/SheetCodec.cpp
    src/app/SheetCodec.h
    src/app/CampaignStore.cpp
    src/app/CampaignStore.h
    src/app/InitiativeModel.cpp
    src/app/InitiativeModel.h
    src/app/NotesModel.cpp
    src/app/NotesModel.h
)

qt_add_executable(dnd_tracker src/main.cpp ${tracker_sources})
set(tracker_qml
        qml/Main.qml
        qml/components/EntryList.qml
        qml/components/Field.qml
        qml/components/Panel.qml
        qml/pages/Campaign.qml
        qml/pages/CatalogPage.qml
        qml/pages/Domain.js
        qml/pages/InventoryPage.qml
        qml/pages/ItemEditor.qml
        qml/pages/RecordCard.qml
        qml/pages/RecordEditor.qml
        qml/pages/Starter.js
        qml/Theme.qml
        qml/components/AppButton.qml
        qml/components/LabeledField.qml
        qml/components/Surface.qml
        qml/components/NumberSpinBox.qml
        qml/components/AppTextArea.qml
        qml/components/SquareCheckBox.qml
        qml/pages/InitiativePage.qml
        qml/pages/CharactersPage.qml
        qml/pages/CharacterSheetPage.qml
        qml/pages/CharacterSheetHost.qml
        qml/pages/ClassicCharacterSheetBook.qml
        qml/pages/ClassicSheetPageOne.qml
        qml/pages/ClassicSheetPageTwo.qml
        qml/pages/ClassicSheetPageThree.qml
        qml/pages/NotesPage.qml
)

qt_add_qml_module(dnd_tracker URI DndTracker VERSION 1.0 QML_FILES ${tracker_qml})

target_include_directories(dnd_tracker PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/src/core
    ${CMAKE_CURRENT_SOURCE_DIR}/src/app
)

target_link_libraries(dnd_tracker PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Qml
    Qt6::Quick
    Qt6::QuickControls2
)

# Linux release archives are relocatable. Keep the executable pointed at the
# sibling lib/ directory instead of whatever Qt/ICU happened to be installed on
# the build runner.
if(UNIX AND NOT APPLE AND NOT ANDROID)
    set_target_properties(dnd_tracker PROPERTIES
        BUILD_RPATH_USE_ORIGIN TRUE
        INSTALL_RPATH "$ORIGIN/../${CMAKE_INSTALL_LIBDIR}"
    )
endif()

if(WIN32)
    set_target_properties(dnd_tracker PROPERTIES WIN32_EXECUTABLE TRUE)
endif()

if(ANDROID)
    set_target_properties(dnd_tracker PROPERTIES
        QT_ANDROID_PACKAGE_SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/android"
        QT_ANDROID_MIN_SDK_VERSION 28
        QT_ANDROID_TARGET_SDK_VERSION 36
        QT_ANDROID_SDK_BUILD_TOOLS_REVISION "36.0.0"
        QT_ANDROID_PACKAGE_NAME "org.dnd_tracker.app"
        QT_ANDROID_VERSION_CODE 20003
        QT_ANDROID_VERSION_NAME "${PROJECT_VERSION}"
    )
endif()

if(BUILD_TESTING AND NOT ANDROID)
    find_package(Qt6 6.8 REQUIRED COMPONENTS Test)
    # Exercise the same source list with real context objects in an isolated profile.
    set(fixture "${CMAKE_CURRENT_BINARY_DIR}/fixtures")
    set(qmldir "module DndTracker\n")
    foreach(source IN LISTS tracker_qml)
        configure_file("${source}" "${fixture}/DndTracker/${source}" COPYONLY)
        if(source MATCHES "[.]qml$")
            get_filename_component(component "${source}" NAME_WE)
            if(component STREQUAL "Theme")
                string(APPEND qmldir "singleton ")
            endif()
            string(APPEND qmldir "${component} 1.0 ${source}\n")
        endif()
    endforeach()
    file(WRITE "${fixture}/DndTracker/qmldir" "${qmldir}")
    configure_file(tests/Smoke.qml "${fixture}/Smoke.qml" COPYONLY)
    qt_add_executable(dnd_tracker_ui_tests tests/UiTests.cpp ${tracker_sources})
    target_include_directories(dnd_tracker_ui_tests PRIVATE src/app src/core)
    target_link_libraries(dnd_tracker_ui_tests PRIVATE Qt6::Test Qt6::Quick Qt6::QuickControls2)
    set_target_properties(dnd_tracker_ui_tests PROPERTIES WIN32_EXECUTABLE FALSE)
    add_test(NAME interface.campaign COMMAND dnd_tracker_ui_tests -o -,txt)
    set_tests_properties(interface.campaign PROPERTIES WORKING_DIRECTORY "${fixture}"
        ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software;QT_FORCE_STDERR_LOGGING=1")
    find_program(TRACKER_NODE NAMES node nodejs)
    if(TRACKER_NODE)
        add_test(NAME domain.inventory COMMAND "${TRACKER_NODE}" "${CMAKE_CURRENT_SOURCE_DIR}/tests/DomainTests.cjs")
    endif()
    qt_add_executable(dnd_tracker_tests
        tests/CoreTests.cpp
        src/app/SheetCodec.cpp
        src/app/SheetCodec.h
        src/app/CampaignStore.cpp
        src/app/CampaignStore.h
        src/app/InitiativeModel.cpp
        src/app/InitiativeModel.h
        src/core/CharacterDocument.cpp
        src/core/CharacterDocument.h
        src/core/JsonUtils.cpp
        src/core/JsonUtils.h
    )
    target_include_directories(dnd_tracker_tests PRIVATE
        ${CMAKE_CURRENT_SOURCE_DIR}/src/app
        ${CMAKE_CURRENT_SOURCE_DIR}/src/core
    )
    target_link_libraries(dnd_tracker_tests PRIVATE
        Qt6::Core
        Qt6::Test
    )
    # Keep QtTest output visible on headless Windows runners. Isolate tests
    # using the process-wide storage directory from the other cases.
    set_target_properties(dnd_tracker_tests PROPERTIES WIN32_EXECUTABLE FALSE)
    foreach(scenario IN ITEMS
        parsesNumericStrings initiativeUsesDexterityModifier
        lssRoundTripPreservesUnknownData rejectsBrokenNestedLssData
        sheetRoundTrip linkedCombat)
        add_test(NAME core-regressions.${scenario} COMMAND dnd_tracker_tests ${scenario} -o -,txt)
        set_tests_properties(core-regressions.${scenario} PROPERTIES
            ENVIRONMENT "QT_FORCE_STDERR_LOGGING=1")
    endforeach()
endif()

install(TARGETS dnd_tracker
    BUNDLE DESTINATION .
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
)

if(UNIX AND NOT APPLE AND NOT ANDROID)
    # Qt's official Linux SDK can keep its private ICU runtime outside the
    # top-level lib/ directory. The generic dependency scanner cannot resolve
    # that runtime on a host whose system ICU has another SONAME, so discover
    # the ICU files inside the Qt prefix itself and install them beside the
    # deployed Qt libraries. No ICU major version is hard-coded here.
    get_filename_component(qt_install_prefix "${Qt6Core_DIR}/../../.." ABSOLUTE)
    file(GLOB_RECURSE qt_icu_runtime_libs
        LIST_DIRECTORIES FALSE
        "${qt_install_prefix}/libicu*.so*"
    )
    if(qt_icu_runtime_libs)
        install(FILES ${qt_icu_runtime_libs}
            DESTINATION ${CMAKE_INSTALL_LIBDIR}
        )
    endif()
endif()

if(NOT ANDROID)
    qt_generate_deploy_qml_app_script(
        TARGET dnd_tracker
        OUTPUT_SCRIPT deploy_script
        NO_UNSUPPORTED_PLATFORM_ERROR
    )
    install(SCRIPT ${deploy_script})
endif()
