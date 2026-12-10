#!/usr/bin/env python3
"""Generate a small Xcode project using only Python's standard library.

This script is the only source for BPMNPreview.xcodeproj and Configuration/*-Info.plist.
The version comes from package.json, so the app, its extension and the release zip agree.
Both are rewritten on every build and are gitignored, so change Info.plist keys here.
The entitlements in Configuration/*.entitlements are written by hand and tracked.
"""
import hashlib
import json
from pathlib import Path
import plistlib

ROOT = Path(__file__).resolve().parent.parent
PROJECT = ROOT / 'BPMNPreview.xcodeproj'
VERSION = json.loads((ROOT / 'package.json').read_text())['version']
objects = {}


def uid(name):
    return hashlib.sha256(name.encode()).hexdigest()[:24].upper()


def obj(key, isa, **fields):
    identifier = uid(key)
    objects[identifier] = dict(isa=isa, **fields)
    return identifier


def encode(value):
    if isinstance(value, dict):
        return '{\n' + '\n'.join(f'{encode(k)} = {encode(v)};' for k, v in value.items()) + '\n}'
    if isinstance(value, list):
        return '(' + ', '.join(encode(item) for item in value) + ')'
    return json.dumps(str(value))


def configs(key, settings):
    items = []
    for name in ['Debug', 'Release']:
        config = dict(settings, SWIFT_OPTIMIZATION_LEVEL='-Onone' if name == 'Debug' else '-O')
        items.append(obj(f'{key}-{name}', 'XCBuildConfiguration', name=name, buildSettings=config))
    return obj(f'{key}-configs', 'XCConfigurationList', buildConfigurations=items,
               defaultConfigurationIsVisible=0, defaultConfigurationName='Release')


def file(path, kind):
    return obj(path, 'PBXFileReference', path=path, sourceTree='<group>', lastKnownFileType=kind)


shared = file('Sources/Shared/DiagramViewController.swift', 'sourcecode.swift')
app_source = file('Sources/App/AppDelegate.swift', 'sourcecode.swift')
preview_source = file('Sources/Preview/PreviewViewController.swift', 'sourcecode.swift')
viewer = file('Resources/Viewer', 'folder')
license_file = file('LICENSE', 'text')
app_icon = file('Resources/Icon/AppIcon.icns', 'image.icns')
app_product = obj('app-product', 'PBXFileReference', path='BPMN Preview.app', sourceTree='BUILT_PRODUCTS_DIR',
                  explicitFileType='wrapper.application')
extension_product = obj('extension-product', 'PBXFileReference', path='BPMNQuickLook.appex', sourceTree='BUILT_PRODUCTS_DIR',
                        explicitFileType='wrapper.app-extension')
products = obj('products', 'PBXGroup', name='Products', sourceTree='<group>', children=[app_product, extension_product])
group = obj('main-group', 'PBXGroup', sourceTree='<group>', children=[shared, app_source, preview_source, viewer, license_file, app_icon, products])

base = dict(SDKROOT='macosx', MACOSX_DEPLOYMENT_TARGET='12.0', SWIFT_VERSION='5.0',
            CLANG_ENABLE_MODULES='YES', CODE_SIGN_STYLE='Automatic', CODE_SIGN_IDENTITY='-',
            ENABLE_HARDENED_RUNTIME='YES', COMBINE_HIDPI_IMAGES='YES',
            CURRENT_PROJECT_VERSION=VERSION, MARKETING_VERSION=VERSION)


def target(key, name, sources, product, product_type, settings, extra_phases=None, dependencies=None, extra_resources=()):
    source_files = [obj(f'{key}-source-{ref}', 'PBXBuildFile', fileRef=ref) for ref in sources]
    resources = [obj(f'{key}-resource-{ref}', 'PBXBuildFile', fileRef=ref) for ref in [viewer, *extra_resources]]
    phases = [obj(f'{key}-sources', 'PBXSourcesBuildPhase', buildActionMask=2147483647,
                  files=source_files, runOnlyForDeploymentPostprocessing=0),
              obj(f'{key}-frameworks', 'PBXFrameworksBuildPhase', buildActionMask=2147483647,
                  files=[], runOnlyForDeploymentPostprocessing=0),
              obj(f'{key}-resources', 'PBXResourcesBuildPhase', buildActionMask=2147483647,
                  files=resources, runOnlyForDeploymentPostprocessing=0)]
    return obj(key, 'PBXNativeTarget', name=name, productName=name, productReference=product,
               productType=product_type, buildConfigurationList=configs(key, dict(base, **settings)),
               buildPhases=phases + (extra_phases or []), buildRules=[], dependencies=dependencies or [])


extension = target('extension', 'BPMNQuickLook', [shared, preview_source], extension_product,
                   'com.apple.product-type.app-extension', dict(
                       PRODUCT_NAME='BPMNQuickLook', PRODUCT_MODULE_NAME='BPMNQuickLook',
                       PRODUCT_BUNDLE_IDENTIFIER='com.afomi.bpmn-js-osx-preview.quicklook',
                       INFOPLIST_FILE='Configuration/Preview-Info.plist',
                       CODE_SIGN_ENTITLEMENTS='Configuration/Preview.entitlements',
                       APPLICATION_EXTENSION_API_ONLY='YES', SKIP_INSTALL='YES',
                       LD_RUNPATH_SEARCH_PATHS='$(inherited) @executable_path/../Frameworks @executable_path/../../../../Frameworks'))
proxy = obj('extension-proxy', 'PBXContainerItemProxy', containerPortal=uid('project'), proxyType=1,
            remoteGlobalIDString=extension, remoteInfo='BPMNQuickLook')
dependency = obj('extension-dependency', 'PBXTargetDependency', target=extension, targetProxy=proxy)
embedded = obj('embed-extension-file', 'PBXBuildFile', fileRef=extension_product, settings={'ATTRIBUTES': ['RemoveHeadersOnCopy']})
embed_phase = obj('embed-extension', 'PBXCopyFilesBuildPhase', name='Embed App Extensions',
                  buildActionMask=2147483647, dstPath='', dstSubfolderSpec=13,
                  files=[embedded], runOnlyForDeploymentPostprocessing=0)
app = target('app', 'BPMNPreview', [shared, app_source], app_product,
             'com.apple.product-type.application', dict(
                 PRODUCT_NAME='BPMN Preview', PRODUCT_MODULE_NAME='BPMNPreview',
                 PRODUCT_BUNDLE_IDENTIFIER='com.afomi.bpmn-js-osx-preview',
                 INFOPLIST_FILE='Configuration/App-Info.plist',
                 CODE_SIGN_ENTITLEMENTS='Configuration/App.entitlements',
                 LD_RUNPATH_SEARCH_PATHS='$(inherited) @executable_path/../Frameworks'),
             [embed_phase], [dependency], extra_resources=[license_file, app_icon])
project_id = obj('project', 'PBXProject', buildConfigurationList=configs('project', {}),
                 compatibilityVersion='Xcode 14.0', developmentRegion='en', knownRegions=['en', 'Base'],
                 mainGroup=group, productRefGroup=products, projectDirPath='', projectRoot='',
                 targets=[app, extension], attributes={'LastUpgradeCheck': '1600', 'BuildIndependentTargetsInParallel': 'YES'})
PROJECT.mkdir(exist_ok=True)
(PROJECT / 'project.pbxproj').write_text('// !$*UTF8*$!\n' + encode(dict(
    archiveVersion=1, classes={}, objectVersion=56, objects=objects, rootObject=project_id)) + '\n')
schemes = PROJECT / 'xcshareddata/xcschemes'
schemes.mkdir(parents=True, exist_ok=True)
(schemes / 'BPMNPreview.xcscheme').write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.3">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">
    <BuildActionEntries>
      <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">
        <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{app}" BuildableName="BPMN Preview.app" BlueprintName="BPMNPreview" ReferencedContainer="container:BPMNPreview.xcodeproj"/>
      </BuildActionEntry>
    </BuildActionEntries>
  </BuildAction>
  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES">
    <BuildableProductRunnable runnableDebuggingMode="0">
      <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{app}" BuildableName="BPMN Preview.app" BlueprintName="BPMNPreview" ReferencedContainer="container:BPMNPreview.xcodeproj"/>
    </BuildableProductRunnable>
  </LaunchAction>
  <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
''')

common_info = dict(CFBundleDevelopmentRegion='en', CFBundleVersion='$(CURRENT_PROJECT_VERSION)',
                   CFBundleShortVersionString='$(MARKETING_VERSION)',
                   CFBundleExecutable='$(EXECUTABLE_NAME)', CFBundleIdentifier='$(PRODUCT_BUNDLE_IDENTIFIER)',
                   CFBundleName='$(PRODUCT_NAME)', CFBundleInfoDictionaryVersion='6.0',
                   LSMinimumSystemVersion='$(MACOSX_DEPLOYMENT_TARGET)',
                   NSHumanReadableCopyright='Copyright © 2026 Ryan Wold. MIT license; bpmn-js has its own license.')
content_type = 'com.afomi.bpmn-js-osx-preview.bpmn'
app_info = dict(common_info, CFBundlePackageType='APPL', NSPrincipalClass='NSApplication', CFBundleIconFile='AppIcon',
                NSHighResolutionCapable=True, NSSupportsAutomaticGraphicsSwitching=True,
                CFBundleDocumentTypes=[dict(CFBundleTypeName='BPMN 2.0 Diagram', CFBundleTypeRole='Viewer',
                                           LSHandlerRank='Alternate', LSItemContentTypes=[content_type])],
                UTImportedTypeDeclarations=[dict(UTTypeIdentifier=content_type, UTTypeDescription='BPMN 2.0 Diagram',
                                                 UTTypeConformsTo=['public.xml'],
                                                 UTTypeTagSpecification={'public.filename-extension': ['bpmn'],
                                                                         'public.mime-type': 'application/bpmn+xml'})])
preview_info = dict(common_info, CFBundlePackageType='XPC!', NSExtension=dict(
    NSExtensionPointIdentifier='com.apple.quicklook.preview', NSExtensionPrincipalClass='PreviewViewController',
    NSExtensionAttributes=dict(QLSupportedContentTypes=[content_type], QLIsDataBasedPreview=False)))
for filename, data in [('App-Info.plist', app_info), ('Preview-Info.plist', preview_info)]:
    with (ROOT / 'Configuration' / filename).open('wb') as output:
        plistlib.dump(data, output, sort_keys=False)
print(f'Generated BPMNPreview.xcodeproj and Info.plist files for version {VERSION}.')
