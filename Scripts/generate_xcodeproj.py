#!/usr/bin/env python3
"""Generates GoogleTaskWidget.xcodeproj with macOS App + WidgetKit Extension targets."""

import hashlib
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROJ_DIR = ROOT / "GoogleTaskWidget.xcodeproj"
SCHEMES_DIR = PROJ_DIR / "xcshareddata" / "xcschemes"

TEAM_ID = "B4M72W2LFN"
APP_BUNDLE_ID = "com.ronald.googletaskwidget"
WIDGET_BUNDLE_ID = "com.ronald.googletaskwidget.widget"
DEPLOYMENT_TARGET = "14.0"


def uid(name: str) -> str:
    return hashlib.md5(name.encode("utf-8")).hexdigest()[:24].upper()


SHARED_FILES = [
    "Shared/AppConfig.swift",
    "Shared/Models.swift",
    "Shared/SharedStore.swift",
    "Shared/GoogleTasksAPI.swift",
    "Shared/GoogleClassroomAPI.swift",
    "Shared/TaskIntents.swift",
]

APP_ONLY_FILES = [
    "GoogleTaskWidgetApp/GoogleTaskWidgetApp.swift",
    "GoogleTaskWidgetApp/GoogleOAuthManager.swift",
    "GoogleTaskWidgetApp/NotificationManager.swift",
    "GoogleTaskWidgetApp/TaskStore.swift",
    "GoogleTaskWidgetApp/Views/MainDashboardView.swift",
    "GoogleTaskWidgetApp/Views/MenuBarView.swift",
    "GoogleTaskWidgetApp/Views/SettingsView.swift",
    "GoogleTaskWidgetApp/Views/TaskDetailView.swift",
]

WIDGET_ONLY_FILES = [
    "GoogleTaskWidgetExtension/GoogleTaskWidgetBundle.swift",
    "GoogleTaskWidgetExtension/GoogleTaskWidget.swift",
    "GoogleTaskWidgetExtension/WidgetViews.swift",
]

EXTRA_FILES = [
    ("GoogleTaskWidgetApp/Info.plist", "text.plist.xml"),
    ("GoogleTaskWidgetApp/GoogleTaskWidget.entitlements", "text.plist.entitlements"),
    ("GoogleTaskWidgetApp/Resources/AppIcon.icns", "image.icns"),
    ("GoogleTaskWidgetExtension/Info.plist", "text.plist.xml"),
    ("GoogleTaskWidgetExtension/GoogleTaskWidgetExtension.entitlements", "text.plist.entitlements"),
]


def generate_pbxproj() -> str:
    # File references
    file_refs = []
    build_files = []

    all_swift = SHARED_FILES + APP_ONLY_FILES + WIDGET_ONLY_FILES
    for rel in all_swift:
        fid = uid(f"fileref:{rel}")
        name = Path(rel).name
        file_refs.append(
            f'\t\t{fid} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; name = "{name}"; path = "{rel}"; sourceTree = "<group>"; }};'
        )

    for rel, ftype in EXTRA_FILES:
        fid = uid(f"fileref:{rel}")
        name = Path(rel).name
        file_refs.append(
            f'\t\t{fid} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = {ftype}; name = "{name}"; path = "{rel}"; sourceTree = "<group>"; }};'
        )

    # Product file references
    app_prod_id = uid("product:GoogleTaskWidget.app")
    widget_prod_id = uid("product:GoogleTaskWidgetExtension.appex")
    file_refs.append(
        f'\t\t{app_prod_id} /* GoogleTaskWidget.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = GoogleTaskWidget.app; sourceTree = BUILT_PRODUCTS_DIR; }};'
    )
    file_refs.append(
        f'\t\t{widget_prod_id} /* GoogleTaskWidgetExtension.appex */ = {{isa = PBXFileReference; explicitFileType = "wrapper.app-extension"; includeInIndex = 0; path = GoogleTaskWidgetExtension.appex; sourceTree = BUILT_PRODUCTS_DIR; }};'
    )

    # Build files for App target
    app_sources_ids = []
    for rel in SHARED_FILES + APP_ONLY_FILES:
        bfid = uid(f"bf:app:{rel}")
        fid = uid(f"fileref:{rel}")
        name = Path(rel).name
        build_files.append(
            f"\t\t{bfid} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {fid} /* {name} */; }};"
        )
        app_sources_ids.append((bfid, name))

    # Build files for Widget target
    widget_sources_ids = []
    for rel in SHARED_FILES + WIDGET_ONLY_FILES:
        bfid = uid(f"bf:widget:{rel}")
        fid = uid(f"fileref:{rel}")
        name = Path(rel).name
        build_files.append(
            f"\t\t{bfid} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {fid} /* {name} */; }};"
        )
        widget_sources_ids.append((bfid, name))

    # Embed widget build file
    embed_widget_bfid = uid("bf:embed:widget")
    build_files.append(
        f"\t\t{embed_widget_bfid} /* GoogleTaskWidgetExtension.appex in Embed Foundation Extensions */ = {{isa = PBXBuildFile; fileRef = {widget_prod_id} /* GoogleTaskWidgetExtension.appex */; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }}; }};"
    )

    # App icon resource build file
    app_icon_rel = "GoogleTaskWidgetApp/Resources/AppIcon.icns"
    app_icon_bfid = uid(f"bf:res:{app_icon_rel}")
    app_icon_fid = uid(f"fileref:{app_icon_rel}")
    build_files.append(
        f"\t\t{app_icon_bfid} /* AppIcon.icns in Resources */ = {{isa = PBXBuildFile; fileRef = {app_icon_fid} /* AppIcon.icns */; }};"
    )

    # Groups
    main_group_id = uid("group:main")
    products_group_id = uid("group:products")
    shared_group_id = uid("group:shared")
    app_group_id = uid("group:app")
    views_group_id = uid("group:app:views")
    widget_group_id = uid("group:widget")

    # Target & phase IDs
    project_id = uid("project:root")
    app_target_id = uid("target:app")
    widget_target_id = uid("target:widget")

    app_sources_phase = uid("phase:app:sources")
    app_frameworks_phase = uid("phase:app:frameworks")
    app_resources_phase = uid("phase:app:resources")
    app_embed_phase = uid("phase:app:embed")

    widget_sources_phase = uid("phase:widget:sources")
    widget_frameworks_phase = uid("phase:widget:frameworks")
    widget_resources_phase = uid("phase:widget:resources")

    dep_proxy_id = uid("proxy:widget")
    dep_id = uid("dep:widget")

    # Config IDs
    proj_cfg_list = uid("cfglist:project")
    proj_debug = uid("cfg:project:debug")
    proj_release = uid("cfg:project:release")

    app_cfg_list = uid("cfglist:app")
    app_debug = uid("cfg:app:debug")
    app_release = uid("cfg:app:release")

    widget_cfg_list = uid("cfglist:widget")
    widget_debug = uid("cfg:widget:debug")
    widget_release = uid("cfg:widget:release")

    def ref_lines(paths):
        return "\n".join(f"\t\t\t\t{uid(f'fileref:{p}')} /* {Path(p).name} */," for p in paths)

    def bf_lines(items):
        return "\n".join(f"\t\t\t\t{bfid} /* {name} in Sources */," for bfid, name in items)

    app_top_files = [p for p in APP_ONLY_FILES if "/Views/" not in p] + [
        "GoogleTaskWidgetApp/Info.plist",
        "GoogleTaskWidgetApp/GoogleTaskWidget.entitlements",
        "GoogleTaskWidgetApp/Resources/AppIcon.icns",
    ]
    app_view_files = [p for p in APP_ONLY_FILES if "/Views/" in p]
    widget_all_files = WIDGET_ONLY_FILES + [
        "GoogleTaskWidgetExtension/Info.plist",
        "GoogleTaskWidgetExtension/GoogleTaskWidgetExtension.entitlements",
    ]

    pbx = f"""// !$*UTF8*$!
{{
\tarchiveVersion = 1;
\tclasses = {{
\t}};
\tobjectVersion = 56;
\tobjects = {{

/* Begin PBXBuildFile section */
{chr(10).join(build_files)}
/* End PBXBuildFile section */

/* Begin PBXContainerItemProxy section */
\t\t{dep_proxy_id} /* PBXContainerItemProxy */ = {{
\t\t\tisa = PBXContainerItemProxy;
\t\t\tcontainerPortal = {project_id} /* Project object */;
\t\t\tproxyType = 1;
\t\t\tremoteGlobalIDString = {widget_target_id};
\t\t\tremoteInfo = GoogleTaskWidgetExtension;
\t\t}};
/* End PBXContainerItemProxy section */

/* Begin PBXCopyFilesBuildPhase section */
\t\t{app_embed_phase} /* Embed Foundation Extensions */ = {{
\t\t\tisa = PBXCopyFilesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tdstPath = "";
\t\t\tdstSubfolderSpec = 13;
\t\t\tfiles = (
\t\t\t\t{embed_widget_bfid} /* GoogleTaskWidgetExtension.appex in Embed Foundation Extensions */,
\t\t\t);
\t\t\tname = "Embed Foundation Extensions";
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXCopyFilesBuildPhase section */

/* Begin PBXFileReference section */
{chr(10).join(file_refs)}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
\t\t{app_frameworks_phase} /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
\t\t{widget_frameworks_phase} /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
\t\t{main_group_id} = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{shared_group_id} /* Shared */,
\t\t\t\t{app_group_id} /* GoogleTaskWidgetApp */,
\t\t\t\t{widget_group_id} /* GoogleTaskWidgetExtension */,
\t\t\t\t{products_group_id} /* Products */,
\t\t\t);
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{products_group_id} /* Products */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{app_prod_id} /* GoogleTaskWidget.app */,
\t\t\t\t{widget_prod_id} /* GoogleTaskWidgetExtension.appex */,
\t\t\t);
\t\t\tname = Products;
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{shared_group_id} /* Shared */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
{ref_lines(SHARED_FILES)}
\t\t\t);
\t\t\tname = Shared;
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{app_group_id} /* GoogleTaskWidgetApp */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
{ref_lines(app_top_files)}
\t\t\t\t{views_group_id} /* Views */,
\t\t\t);
\t\t\tname = GoogleTaskWidgetApp;
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{views_group_id} /* Views */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
{ref_lines(app_view_files)}
\t\t\t);
\t\t\tname = Views;
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{widget_group_id} /* GoogleTaskWidgetExtension */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
{ref_lines(widget_all_files)}
\t\t\t);
\t\t\tname = GoogleTaskWidgetExtension;
\t\t\tsourceTree = "<group>";
\t\t}};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
\t\t{app_target_id} /* GoogleTaskWidget */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {app_cfg_list} /* Build configuration list for PBXNativeTarget "GoogleTaskWidget" */;
\t\t\tbuildPhases = (
\t\t\t\t{app_sources_phase} /* Sources */,
\t\t\t\t{app_frameworks_phase} /* Frameworks */,
\t\t\t\t{app_resources_phase} /* Resources */,
\t\t\t\t{app_embed_phase} /* Embed Foundation Extensions */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t\t{dep_id} /* PBXTargetDependency */,
\t\t\t);
\t\t\tname = GoogleTaskWidget;
\t\t\tproductName = GoogleTaskWidget;
\t\t\tproductReference = {app_prod_id} /* GoogleTaskWidget.app */;
\t\t\tproductType = "com.apple.product-type.application";
\t\t}};
\t\t{widget_target_id} /* GoogleTaskWidgetExtension */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {widget_cfg_list} /* Build configuration list for PBXNativeTarget "GoogleTaskWidgetExtension" */;
\t\t\tbuildPhases = (
\t\t\t\t{widget_sources_phase} /* Sources */,
\t\t\t\t{widget_frameworks_phase} /* Frameworks */,
\t\t\t\t{widget_resources_phase} /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t);
\t\t\tname = GoogleTaskWidgetExtension;
\t\t\tproductName = GoogleTaskWidgetExtension;
\t\t\tproductReference = {widget_prod_id} /* GoogleTaskWidgetExtension.appex */;
\t\t\tproductType = "com.apple.product-type.app-extension";
\t\t}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
\t\t{project_id} /* Project object */ = {{
\t\t\tisa = PBXProject;
\t\t\tattributes = {{
\t\t\t\tBuildIndependentTargetsInParallel = 1;
\t\t\t\tLastSwiftUpdateCheck = 1600;
\t\t\t\tLastUpgradeCheck = 1600;
\t\t\t\tTargetAttributes = {{
\t\t\t\t\t{app_target_id} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;
\t\t\t\t\t}};
\t\t\t\t\t{widget_target_id} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;
\t\t\t\t\t}};
\t\t\t\t}};
\t\t\t}};
\t\t\tbuildConfigurationList = {proj_cfg_list} /* Build configuration list for PBXProject "GoogleTaskWidget" */;
\t\t\tcompatibilityVersion = "Xcode 14.0";
\t\t\tdevelopmentRegion = en;
\t\t\thasScannedForEncodings = 0;
\t\t\tknownRegions = (
\t\t\t\ten,
\t\t\t\tid,
\t\t\t\tBase,
\t\t\t);
\t\t\tmainGroup = {main_group_id};
\t\t\tproductRefGroup = {products_group_id} /* Products */;
\t\t\tprojectDirPath = "";
\t\t\tprojectRoot = "";
\t\t\ttargets = (
\t\t\t\t{app_target_id} /* GoogleTaskWidget */,
\t\t\t\t{widget_target_id} /* GoogleTaskWidgetExtension */,
\t\t\t);
\t\t}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
\t\t{app_resources_phase} /* Resources */ = {{
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t\t{app_icon_bfid} /* AppIcon.icns in Resources */,
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
\t\t{widget_resources_phase} /* Resources */ = {{
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
\t\t{app_sources_phase} /* Sources */ = {{
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{bf_lines(app_sources_ids)}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
\t\t{widget_sources_phase} /* Sources */ = {{
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{bf_lines(widget_sources_ids)}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXSourcesBuildPhase section */

/* Begin PBXTargetDependency section */
\t\t{dep_id} /* PBXTargetDependency */ = {{
\t\t\tisa = PBXTargetDependency;
\t\t\ttarget = {widget_target_id} /* GoogleTaskWidgetExtension */;
\t\t\ttargetProxy = {dep_proxy_id} /* PBXContainerItemProxy */;
\t\t}};
/* End PBXTargetDependency section */

/* Begin XCBuildConfiguration section */
\t\t{proj_debug} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCOPY_PHASE_STRIP = NO;
\t\t\t\tDEBUG_INFORMATION_FORMAT = dwarf;
\t\t\t\tDEVELOPMENT_TEAM = {TEAM_ID};
\t\t\t\tENABLE_STRICT_OBJC_MSGSEND = YES;
\t\t\t\tENABLE_TESTABILITY = YES;
\t\t\t\tGCC_OPTIMIZATION_LEVEL = 0;
\t\t\t\tMACOSX_DEPLOYMENT_TARGET = {DEPLOYMENT_TARGET};
\t\t\t\tMTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;
\t\t\t\tONLY_ACTIVE_ARCH = YES;
\t\t\t\tSDKROOT = macosx;
\t\t\t\tSWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG $(inherited)";
\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-Onone";
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{proj_release} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCOPY_PHASE_STRIP = NO;
\t\t\t\tDEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
\t\t\t\tDEVELOPMENT_TEAM = {TEAM_ID};
\t\t\t\tENABLE_NS_ASSERTIONS = NO;
\t\t\t\tENABLE_STRICT_OBJC_MSGSEND = YES;
\t\t\t\tMACOSX_DEPLOYMENT_TARGET = {DEPLOYMENT_TARGET};
\t\t\t\tSDKROOT = macosx;
\t\t\t\tSWIFT_COMPILATION_MODE = wholemodule;
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t}};
\t\t\tname = Release;
\t\t}};
\t\t{app_debug} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tCODE_SIGN_ENTITLEMENTS = GoogleTaskWidgetApp/GoogleTaskWidget.entitlements;
\t\t\t\tCODE_SIGN_IDENTITY = "Apple Development";
\t\t\t\tCOMBINE_HIDPI_IMAGES = YES;
\t\t\t\tCURRENT_PROJECT_VERSION = 4;
\t\t\t\tDEVELOPMENT_TEAM = {TEAM_ID};
\t\t\t\tENABLE_HARDENED_RUNTIME = YES;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = GoogleTaskWidgetApp/Info.plist;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/../Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.3;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = {APP_BUNDLE_ID};
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{app_release} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tCODE_SIGN_ENTITLEMENTS = GoogleTaskWidgetApp/GoogleTaskWidget.entitlements;
\t\t\t\tCODE_SIGN_IDENTITY = "Apple Development";
\t\t\t\tCOMBINE_HIDPI_IMAGES = YES;
\t\t\t\tCURRENT_PROJECT_VERSION = 4;
\t\t\t\tDEVELOPMENT_TEAM = {TEAM_ID};
\t\t\t\tENABLE_HARDENED_RUNTIME = YES;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = GoogleTaskWidgetApp/Info.plist;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/../Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.3;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = {APP_BUNDLE_ID};
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;
\t\t\t}};
\t\t\tname = Release;
\t\t}};
\t\t{widget_debug} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tCODE_SIGN_ENTITLEMENTS = GoogleTaskWidgetExtension/GoogleTaskWidgetExtension.entitlements;
\t\t\t\tCODE_SIGN_IDENTITY = "Apple Development";
\t\t\t\tCURRENT_PROJECT_VERSION = 4;
\t\t\t\tDEVELOPMENT_TEAM = {TEAM_ID};
\t\t\t\tENABLE_HARDENED_RUNTIME = YES;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = GoogleTaskWidgetExtension/Info.plist;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/../Frameworks",
\t\t\t\t\t"@executable_path/../../../../Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.3;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = {WIDGET_BUNDLE_ID};
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSKIP_INSTALL = YES;
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{widget_release} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tCODE_SIGN_ENTITLEMENTS = GoogleTaskWidgetExtension/GoogleTaskWidgetExtension.entitlements;
\t\t\t\tCODE_SIGN_IDENTITY = "Apple Development";
\t\t\t\tCURRENT_PROJECT_VERSION = 4;
\t\t\t\tDEVELOPMENT_TEAM = {TEAM_ID};
\t\t\t\tENABLE_HARDENED_RUNTIME = YES;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = GoogleTaskWidgetExtension/Info.plist;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/../Frameworks",
\t\t\t\t\t"@executable_path/../../../../Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.3;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = {WIDGET_BUNDLE_ID};
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSKIP_INSTALL = YES;
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;
\t\t\t}};
\t\t\tname = Release;
\t\t}};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
\t\t{proj_cfg_list} /* Build configuration list for PBXProject "GoogleTaskWidget" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{proj_debug} /* Debug */,
\t\t\t\t{proj_release} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\t{app_cfg_list} /* Build configuration list for PBXNativeTarget "GoogleTaskWidget" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{app_debug} /* Debug */,
\t\t\t\t{app_release} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\t{widget_cfg_list} /* Build configuration list for PBXNativeTarget "GoogleTaskWidgetExtension" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{widget_debug} /* Debug */,
\t\t\t\t{widget_release} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
/* End XCConfigurationList section */
\t}};
\trootObject = {project_id} /* Project object */;
}}
"""
    return pbx


def generate_scheme() -> str:
    app_target_id = uid("target:app")
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{app_target_id}"
               BuildableName = "GoogleTaskWidget.app"
               BlueprintName = "GoogleTaskWidget"
               ReferencedContainer = "container:GoogleTaskWidget.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{app_target_id}"
            BuildableName = "GoogleTaskWidget.app"
            BlueprintName = "GoogleTaskWidget"
            ReferencedContainer = "container:GoogleTaskWidget.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
</Scheme>
"""


def main():
    PROJ_DIR.mkdir(parents=True, exist_ok=True)
    SCHEMES_DIR.mkdir(parents=True, exist_ok=True)
    (PROJ_DIR / "project.pbxproj").write_text(generate_pbxproj(), encoding="utf-8")
    (SCHEMES_DIR / "GoogleTaskWidget.xcscheme").write_text(generate_scheme(), encoding="utf-8")
    print(f"Generated {PROJ_DIR}")


if __name__ == "__main__":
    main()
