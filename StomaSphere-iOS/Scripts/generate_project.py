from pathlib import Path
import hashlib,json
root=Path(__file__).resolve().parents[1]
objects={}
def ident(name):return hashlib.sha1(name.encode()).hexdigest()[:24].upper()
def add(key,isa,**kwargs):
 i=ident(key);objects[i]={'isa':isa,**kwargs};return i
def group(name,children,path=None):return add(name,'PBXGroup',children=children,**({'path':path} if path else {}),sourceTree='<group>')
def ref(path,kind):return add('file:'+path,'PBXFileReference',lastKnownFileType=kind,path=Path(path).name,sourceTree='<group>')
appfiles=sorted((root/'StomaSphere').rglob('*.swift'))
tests=sorted((root/'StomaSphereTests').glob('*.swift'));uitests=sorted((root/'StomaSphereUITests').glob('*.swift'))
def filegroup(directory):
 children=[]
 for p in sorted((root/directory).iterdir()):
  rel=str(p.relative_to(root))
  if p.is_dir() and p.suffix!='.xcassets': children.append(filegroup(rel))
  else:
   kind={'.jpg':'image.jpeg','.png':'image.png','.swift':'sourcecode.swift','.plist':'text.plist.xml','.xcassets':'folder.assetcatalog','.xcprivacy':'text.xml'}.get(p.suffix,'text')
   children.append(ref(rel,kind))
 return group('group:'+directory,children,Path(directory).name)
appgroup=filegroup('StomaSphere');testgroup=filegroup('StomaSphereTests');uigroup=filegroup('StomaSphereUITests')
products=[];targets=[];targetids={n:ident('target:'+n) for n in ['StomaSphere','StomaSphereTests','StomaSphereUITests']}
for name,files,ptype,ext in [('StomaSphere',appfiles,'application','app'),('StomaSphereTests',tests,'bundle.unit-test','xctest'),('StomaSphereUITests',uitests,'bundle.ui-testing','xctest')]:
 prod=add('product:'+name,'PBXFileReference',explicitFileType='wrapper.application' if ext=='app' else 'wrapper.cfbundle',includeInIndex=0,path=name+'.'+ext,sourceTree='BUILT_PRODUCTS_DIR');products.append(prod)
 buildrefs=[]
 for f in files:
  rel=str(f.relative_to(root));buildrefs.append(add('build:'+rel,'PBXBuildFile',fileRef=ident('file:'+rel)))
 phases=[add('sources:'+name,'PBXSourcesBuildPhase',buildActionMask=2147483647,files=buildrefs,runOnlyForDeploymentPostprocessing=0),add('frameworks:'+name,'PBXFrameworksBuildPhase',buildActionMask=2147483647,files=[],runOnlyForDeploymentPostprocessing=0)]
 resourcefiles=[]
 if name=='StomaSphere':
  for rel in ['StomaSphere/Assets.xcassets','StomaSphere/Resources/PrivacyInfo.xcprivacy']:
   resourcefiles.append(add('build:'+rel,'PBXBuildFile',fileRef=ident('file:'+rel)))
 phases.append(add('resources:'+name,'PBXResourcesBuildPhase',buildActionMask=2147483647,files=resourcefiles,runOnlyForDeploymentPostprocessing=0))
 configs=[]
 for conf in ['Debug','Release']:
  settings={'PRODUCT_NAME':'$(TARGET_NAME)','PRODUCT_BUNDLE_IDENTIFIER':'edu.stomasphere.prototype'+('' if name=='StomaSphere' else '.'+name),'SWIFT_VERSION':'5.0','TARGETED_DEVICE_FAMILY':'1,2','CODE_SIGN_STYLE':'Automatic','COPY_PHASE_STRIP':'NO','SWIFT_EMIT_LOC_STRINGS':'YES','IPHONEOS_DEPLOYMENT_TARGET':'17.0','SUPPORTED_PLATFORMS':'iphoneos iphonesimulator','SUPPORTS_MACCATALYST':'NO','SWIFT_TREAT_WARNINGS_AS_ERRORS':'YES'}
  if name=='StomaSphere': settings.update({'INFOPLIST_FILE':'StomaSphere/Resources/Info.plist','ASSETCATALOG_COMPILER_APPICON_NAME':'AppIcon','ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME':'AccentColor','ENABLE_PREVIEWS':'YES'})
  else:
   settings['GENERATE_INFOPLIST_FILE']='YES'
   if name=='StomaSphereTests':settings.update({'TEST_HOST':'$(BUILT_PRODUCTS_DIR)/StomaSphere.app/StomaSphere','BUNDLE_LOADER':'$(TEST_HOST)'})
   else:settings['TEST_TARGET_NAME']='StomaSphere'
  configs.append(add('config:'+name+conf,'XCBuildConfiguration',buildSettings=settings,name=conf))
 configlist=add('configs:'+name,'XCConfigurationList',buildConfigurations=configs,defaultConfigurationIsVisible=0,defaultConfigurationName='Release')
 dependencies=[]
 if name!='StomaSphere':
  proxy=add('proxy:'+name,'PBXContainerItemProxy',containerPortal=ident('project'),proxyType=1,remoteGlobalIDString=targetids['StomaSphere'],remoteInfo='StomaSphere')
  dependencies.append(add('dep:'+name,'PBXTargetDependency',target=targetids['StomaSphere'],targetProxy=proxy))
 targets.append(add('target:'+name,'PBXNativeTarget',buildConfigurationList=configlist,buildPhases=phases,buildRules=[],dependencies=dependencies,name=name,productName=name,productReference=prod,productType='com.apple.product-type.'+ptype))
prodgroup=group('Products',products);objects[prodgroup]['name']='Products'
main=group('main',[appgroup,testgroup,uigroup,prodgroup])
projectconfigs=[]
for conf in ['Debug','Release']:
 settings={'SDKROOT':'iphoneos','IPHONEOS_DEPLOYMENT_TARGET':'17.0','CLANG_ENABLE_MODULES':'YES','CLANG_ENABLE_OBJC_ARC':'YES','ENABLE_USER_SCRIPT_SANDBOXING':'YES','SWIFT_VERSION':'5.0','SWIFT_OPTIMIZATION_LEVEL':'-Onone' if conf=='Debug' else '-O','DEBUG_INFORMATION_FORMAT':'dwarf' if conf=='Debug' else 'dwarf-with-dsym','ENABLE_TESTABILITY':'YES' if conf=='Debug' else 'NO','GCC_PREPROCESSOR_DEFINITIONS':['DEBUG=1','$(inherited)'] if conf=='Debug' else ['$(inherited)'],'SWIFT_ACTIVE_COMPILATION_CONDITIONS':'DEBUG' if conf=='Debug' else '', 'ONLY_ACTIVE_ARCH':'YES' if conf=='Debug' else 'NO'}
 projectconfigs.append(add('projectconfig:'+conf,'XCBuildConfiguration',buildSettings=settings,name=conf))
pc=add('projectconfigs','XCConfigurationList',buildConfigurations=projectconfigs,defaultConfigurationIsVisible=0,defaultConfigurationName='Release')
pr=add('project','PBXProject',attributes={'BuildIndependentTargetsInParallel':'YES','LastUpgradeCheck':'1660','TargetAttributes':{tid:{'CreatedOnToolsVersion':'16.0'} for tid in targets}},buildConfigurationList=pc,compatibilityVersion='Xcode 14.0',developmentRegion='en',hasScannedForEncodings=0,knownRegions=['en','Base'],mainGroup=main,productRefGroup=prodgroup,projectDirPath='',projectRoot='',targets=targets)
def serial(v,indent=0):
 if isinstance(v,dict): return '{\n'+''.join('\t'*(indent+1)+json.dumps(k)+' = '+serial(val,indent+1)+';\n' for k,val in v.items())+'\t'*indent+'}'
 if isinstance(v,list):return '(\n'+''.join('\t'*(indent+1)+serial(val,indent+1)+',\n' for val in v)+'\t'*indent+')'
 if isinstance(v,int):return str(v)
 return json.dumps(str(v))
proj=root/'StomaSphere.xcodeproj';proj.mkdir(exist_ok=True)
(proj/'project.pbxproj').write_text('// !$*UTF8*$!\n'+serial({'archiveVersion':1,'classes':{},'objectVersion':56,'objects':objects,'rootObject':pr})+'\n')
schemes=proj/'xcshareddata/xcschemes';schemes.mkdir(parents=True,exist_ok=True)
def buildref(name):return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{targetids[name]}" BuildableName="{name}.{ "app" if name=="StomaSphere" else "xctest" }" BlueprintName="{name}" ReferencedContainer="container:StomaSphere.xcodeproj"/>'
(schemes/'StomaSphere.xcscheme').write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1660" version="1.3">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{buildref('StomaSphere')}</BuildActionEntry></BuildActionEntries></BuildAction>
<TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables>{''.join(f'<TestableReference skipped="NO">{buildref(n)}</TestableReference>' for n in ['StomaSphereTests','StomaSphereUITests'])}</Testables></TestAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{buildref('StomaSphere')}</BuildableProductRunnable></LaunchAction>
<ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{buildref('StomaSphere')}</BuildableProductRunnable></ProfileAction>
<AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>''')
