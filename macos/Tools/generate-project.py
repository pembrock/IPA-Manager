from pathlib import Path
import hashlib
root = Path(__file__).resolve().parent.parent
out = root / 'IPA Manager.xcodeproj'
out.mkdir(exist_ok=True)
def uid(s): return hashlib.sha1(s.encode()).hexdigest()[:24].upper()
objects = []
def obj(key, value): objects.append(f'{uid(key)} = {{ {value} }};'); return uid(key)
sources = sorted((root / 'Sources').glob('*.swift'))
resources = sorted((root / 'Resources').iterdir()) + [root / 'Runtime' / 'pwsh']
refs=[]; src=[]; res=[]
for file in sources + resources:
    rel=str(file.relative_to(root)); ref=obj(rel, f'isa = PBXFileReference; '+('lastKnownFileType = folder; ' if file.is_dir() else '')+f'path = "{rel}"; sourceTree = SOURCE_ROOT;')
    refs.append(ref)
    build=obj('build'+rel, f'isa = PBXBuildFile; fileRef = {ref};')
    (src if file in sources else res).append(build)
product=obj('product', 'isa = PBXFileReference; explicitFileType = wrapper.application; path = "IPA Manager.app"; sourceTree = BUILT_PRODUCTS_DIR;')
main=obj('main', f'isa = PBXGroup; children = ({",".join(refs)},{product}); sourceTree = "<group>";')
sp=obj('sources', f'isa = PBXSourcesBuildPhase; files = ({",".join(src)}); buildActionMask = 2147483647; runOnlyForDeploymentPostprocessing = 0;')
rp=obj('resources', f'isa = PBXResourcesBuildPhase; files = ({",".join(res)}); buildActionMask = 2147483647; runOnlyForDeploymentPostprocessing = 0;')
fp=obj('frameworks', 'isa = PBXFrameworksBuildPhase; files = (); buildActionMask = 2147483647; runOnlyForDeploymentPostprocessing = 0;')
finalize=obj('finalize', 'isa = PBXShellScriptBuildPhase; buildActionMask = 2147483647; files = (); inputPaths = (); outputPaths = (); runOnlyForDeploymentPostprocessing = 0; alwaysOutOfDate = 1; name = "Finalize bundled runtime"; shellPath = /bin/sh; shellScript = "python3 \\"$SRCROOT/Tools/prepare-bundle.py\\" \\"$TARGET_BUILD_DIR/$WRAPPER_NAME\\"";')
configs=[]; projectconfigs=[]
for name in ['Debug','Release']:
    settings='ALWAYS_SEARCH_USER_PATHS = NO; SDKROOT = macosx; MACOSX_DEPLOYMENT_TARGET = 27.0; SWIFT_VERSION = 5.0; CODE_SIGN_IDENTITY = "-"; CODE_SIGN_STYLE = Manual; ENABLE_APP_SANDBOX = NO; ENABLE_HARDENED_RUNTIME = NO; PRODUCT_BUNDLE_IDENTIFIER = ru.pembrock.IPAManager; PRODUCT_NAME = "IPA Manager"; GENERATE_INFOPLIST_FILE = YES; INFOPLIST_KEY_LSApplicationCategoryType = "public.app-category.utilities"; INFOPLIST_KEY_CFBundleDisplayName = "IPA Manager"; INFOPLIST_FILE = Config/Info.plist; CURRENT_PROJECT_VERSION = 2; MARKETING_VERSION = 0.2.0; COMBINE_HIDPI_IMAGES = YES;'
    if name == 'Debug': settings += ' SWIFT_OPTIMIZATION_LEVEL = "-Onone"; SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;'
    configs.append(obj('config'+name, f'isa = XCBuildConfiguration; name = {name}; buildSettings = {{ {settings} }};'))
    projectconfigs.append(obj('projectconfig'+name, f'isa = XCBuildConfiguration; name = {name}; buildSettings = {{}};'))
cl=obj('configs', f'isa = XCConfigurationList; buildConfigurations = ({",".join(configs)}); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
pcl=obj('projectconfigs', f'isa = XCConfigurationList; buildConfigurations = ({",".join(projectconfigs)}); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
target=obj('target', f'isa = PBXNativeTarget; buildConfigurationList = {cl}; buildPhases = ({sp},{fp},{rp},{finalize}); buildRules = (); dependencies = (); name = "IPA Manager"; productName = "IPA Manager"; productReference = {product}; productType = "com.apple.product-type.application";')
project=obj('project', f'isa = PBXProject; attributes = {{ LastUpgradeCheck = 2720; }}; buildConfigurationList = {pcl}; compatibilityVersion = "Xcode 14.0"; developmentRegion = en; hasScannedForEncodings = 0; knownRegions = (en,ru); mainGroup = {main}; projectDirPath = ""; projectRoot = ""; targets = ({target});')
(out / 'project.pbxproj').write_text('// !$*UTF8*$!\n{ archiveVersion = 1; classes = {}; objectVersion = 56; objects = {\n'+'\n'.join(objects)+f'\n}}; rootObject = {project}; }}\n')
