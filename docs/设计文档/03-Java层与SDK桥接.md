# AideKids 情报 03 — Java 层与原生/SDK 桥接

> 对象：AideKids-release.apk（com.aidekids.mm，versionName 1.0.19 / versionCode 20，minSdk 21 / targetSdk 34，AGP 8.0.2 构建）
> 签名：C=CN, ST=Hunan, L=Changsha, O=Changsha Kezhi Software Company Limited, OU=Product Team, CN=AideKids（SHA256 00:5C:F6:B9:6B:96:...；有效期 2025-04-05 → 2050-03-30，Serial=1）
> 主材料：`jadx_out/`（Java 反编译）、`apk_extracted/`（解包）、`bc/common-bundle_strings.txt` 等字节码字符串流（JS 侧）、`libcocos.so`（native 侧）

---

## 1. 入口与生命周期

### 1.1 Activity 入口
- 入口 Activity：`com.cocos.game.AppActivity`（Launcher，`launchMode=singleTask(2)`，`screenOrientation=6(sensorLandscape)`，`configChanges=3488`），Manifest 证据：`apk_extracted/AndroidManifest.xml`（AXML 解析 dump）。
- `AppActivity extends com.cocos.lib.CocosActivity extends com.google.androidgamesdk.GameActivity`（Cocos 3.8 原生管线）。
  - `jadx_out/sources/com/cocos/game/AppActivity.java:27`
  - `jadx_out/sources/com/cocos/lib/CocosActivity.java:17`
- 引擎库加载：`CocosActivity.onLoadNativeLibraries()` 读 Manifest meta-data `android.app.lib_name=cocos` → `System.loadLibrary("cocos")` → `onCreateNative()`。
  - `jadx_out/sources/com/cocos/lib/CocosActivity.java:78-89,118-119`
- onCreate 顺序（AppActivity.java:179-187）：`SDKWrapper.shared().init(this)` → 记录版本号 → `new AppPay(this)` → `WXApp.getInstance().initialize(this, Constants.WX_APP_ID)` → `new AsrOnlineAnalyse(this)`。
- 引擎启动参数（`apk_extracted/assets/src/settings.json`）：
  - `CocosEngine: 3.8.2`，platform=android，debug=false，设计分辨率 1280x720 (policy 3, exactFit)
  - `launch.launchScene: db://assets/launcher/Launcher.scene`
  - projectBundles: internal / framework / resources / common-bundle / main / language-en / language-zh / main-scene / t2bundle；preloadBundles: resources+main
  - plugins.jsList: `assets/a-framework/_TNT.js`、`assets/preload.js`（自研 TNT 框架随引擎插件加载）
  - assets.server=""、remoteBundles=[]（资源协议版本全部本地打包；热更走自研 HotUpdate/UpdatePanel 而非 Cocos remote bundle）
- JS 启动脚本：`assets/main.js`（SystemJS：加载 `src/system.bundle.js` → import-map `cc → src/cocos-js/cc.js` → application.js → engine-adapter.js），`assets/src/import-map.json`。

### 1.2 生命周期转发（SDKWrapper 模式）
- `com.cocos.service.SDKWrapper`（`jadx_out/sources/com/cocos/service/SDKWrapper.java`）：单例，定义 `SDKInterface`（init/onStart/onResume/onPause/onStop/onDestroy/onBackPressed/onLowMemory/onNewIntent/onActivityResult/onConfigurationChanged/onSaveInstanceState/onRestoreInstanceState 共 13 个回调），从 assets `service.json` 的 `serviceClasses` 数组反射实例化第三方 SDK 适配器。
  - **本包 assets 里没有 service.json**（apk_extracted/assets 下无此文件），即当前渠道该机制为空壳——这是 Cocos 官方“service 市场”的预留位。
- AppActivity 把全部生命周期事件转发给 SDKWrapper（AppActivity.java:160-262），onDestroy 仅在 isTaskRoot 时销毁 SDKWrapper 与 `mAsrOnlineAnalyse.Destroy()`（191-198）。
- `onRequestPermissionsResult` 转给 `mAsrOnlineAnalyse`（AppActivity.java:220-222）——唯一的运行时权限消费者。

### 1.3 AndroidManifest 权限逐条（用途）
| 权限 | 用途 | 消费方 |
|---|---|---|
| android.permission.INTERNET | 全部网络（支付/登录/资源/ASR 云端） | 引擎 okhttp、微信/支付宝 SDK、HMS |
| android.permission.ACCESS_NETWORK_STATE | 网络状态判断（CocosHelper.getNetworkType、HMS 可用性） | 引擎 + HMS base |
| android.permission.ACCESS_WIFI_STATE | WiFi 状态（HMS 统计/网络库） | HMS network/hatool |
| android.permission.RECORD_AUDIO | 语音识别录音 | `AsrOnlineAnalyse.initAsr` 动态申请（requestCode=1），`jadx_out/sources/com/cocos/voice/AsrOnlineAnalyse.java:148-177` |

- `<queries>`（包可见性声明）：`com.eg.android.AlipayGphone`、`hk.alipay.wallet`、`com.tencent.mm`（微信）、scheme=`tbopen`（淘宝/阿里系跳转预留）、华为 HMS core aidl action。`isAlipayInstalled()` 依赖此查询（AppActivity.java:101-108）。
- uses-library：`org.apache.http.legacy`（required=false，支付宝 SDK 旧依赖）。
- usesCleartextTraffic=true、allowBackup=true、extractNativeLibs=true（application 属性，AXM L 0x12/-1 即 true）。
- 组件：`com.cocos.lib.CocosEditBoxActivity`（JSB 输入框）、微信两个 wxapi Activity + 别名（详见 §2）、支付宝 SDK 6 个 Activity（详见 §3）、华为 `BridgeActivity`/`EnableServiceActivity`、`AGConnectInitializeProvider`（authority `com.aidekids.mm.AGCInitializeProvider`）+ `ServiceDiscovery`。
- 渠道包标志：**无渠道 meta-data、无 channel 字段**；resources.arsc 中 app_name=AideKids。是单一正式渠道包。
- 华为侧 meta-data：`com.huawei.hms.client.appid = 113800301`；ml-asr 3.7.0.301；base 6.6.0.300。

---

## 2. 微信 SDK（登录 / 支付 / 分享）

- 依赖：`com.tencent.mm.opensdk`（微信 OpenSDK，jadx_out/sources/com/tencent/mm/opensdk/ 共 99 个 java，含 modelmsg/modelpay/openapi 全家桶——但业务只用了其中 2 个）。
- AppID：`Constants.WX_APP_ID = "wxa120822ff6809972"`（`jadx_out/sources/com/cocos/game/Constants.java:5`）。

### 2.1 接入的功能
| 功能 | 状态 | Java 实现 |
|---|---|---|
| 微信 OAuth 登录 | ✅ | `WXApp.sendAuthReq()`：`SendAuth.Req{scope=snsapi_userinfo, state="temp_state"}`（WXApp.java:78-83）。**注意 state 是硬编码常量，无 CSRF 防护** |
| 微信支付 | ✅ | `WXPay.sendReq(WXPayReq)` → `PayReq{appid/partnerid/prepayid/package=Sign=WXPay/noncestr/timestamp/sign}`（WXPay.java:20-47），七字段由 JS 传 JSON（服务端预下单返回），Java 仅拉起收银台 |
| 分享（好友/朋友圈） | ❌ | WXApp 无 SendMessageToWX 调用；JS 侧 `share` 字符串属于 Platform 接口名占位，Android 无实现 |
| 客服微信 | ✅（非 SDK） | JS 常量 `wxidAideKids` / `wxAideKids`（bc/common-bundle_strings.txt 偏移 158241/154593），通过剪贴板+跳转微信实现，不走 SDK |

### 2.2 回调链路
- 登录回调：`com.cocos.weixin.wxapi.WXEntryActivity`（`jadx_out/sources/com/cocos/weixin/wxapi/WXEntryActivity.java:12-37`）→ `WXApp.onResp()` —— **只弹 Toast 显示 errcode（WXApp.java:55-76），不回传 JS**。code 换 token 完全在 JS/服务端侧：JS 通过轮询登录接口拿结果（`user/v2/auto-login` 等）。
- 支付回调：`com.cocos.wxpay.wxapi.WXPayEntryActivity`（WXPayEntryActivity.java:12-41）`onResp` type==5 → `WXAPI.onResp(errCode,errStr)` → `WXPay.OnPayListener.onPayResult(WXPayResult)` → AppActivity 内部类 `a`：
  `CocosHelper.runOnGameThread(...)` + `CocosJavascriptJavaBridge.evalString(String.format("tnt.game.asr.apppayResult(0,%s,\"%s\")", isSuccess, message))`（AppActivity.java:35-53，41 行）。
  - **JSB 回调函数名放在 `tnt.game.asr` 命名空间下（历史命名残留），0 表示微信渠道。**
- Manifest 用 activity-alias 把包名路径 `com.aidekids.mm.wxapi.WXPayEntryActivity / WXEntryActivity` 映射到 `com.cocos.*.wxapi.*`（微信要求回调类必须在 `包名.wxapi` 下），这是“引擎通用包名 + 渠道包名”的适配技巧。

---

## 3. 支付（微信 / 支付宝 / 其它）

### 3.1 Java 侧结构
- 门面：`com.cocos.apppay.AppPay implements IAppPay`（AppPay.java:10-93）——懒加载单例式持有 `WXPay` 与 `AliPay`，方法对：`sendWXPayReq(req, listener)` / `sendAliPayReq(orderStr, listener)` / `checkAliAuth(authStr, listener)`。
- 微信支付实现：§2.2（apppay=App 内拉起收银台；nativepay/QR=JS 侧用 `getWxpayQRCodeServer` 拿 codeUrl 自绘二维码 + `startPollingOrderStatus` 轮询 `pay/wxpay/order/status`，**不走 Java**）。
- 支付宝实现：`com.cocos.alipay.AliPay`（AliPay.java:14-117）
  - 支付：单线程 Executor 中 `new PayTask(activity).payV2(orderInfo, true)`（64 行）——标准 alipay-sdk-common 15.x app 支付；
  - 授权：`new AuthTask(activity).authV2(authInfo, true)`（45 行），结果解析 `AliAuthResult`（auth_code/alipay_open_id/result_code，AliAuthResult.java:12-33）——**有授权能力但 AppActivity 未暴露 checkAliAuth 给 JS**（AppActivity 无对应静态方法），属于预留。
  - orderInfo 由 JS 传完整签名串（`OrderInfoUtils.buildOrderInfo` 仅做 map 拼接：app_id/method=biz.alipay.trade.app.pay/format/charset/sign_type=RSA2/sign/timestamp/version/notify_url/biz_content，OrderInfoUtils.java:57-89）。
- Manifest 注册 6 个支付宝 Activity：`H5PayActivity`、`H5AuthActivity`、`PayResultActivity`、`AlipayResultActivity`、`H5OpenAuthActivity`、`APayEntranceActivity`（新版 SDK 才有后两者）。

### 3.2 支付回调（Java→JS）
- 支付宝：AppActivity 内部类 `b`（AppActivity.java:56-76）：成功时 `evalString("tnt.game.asr.apppayResult(1,%s,\"%s\")", isSuccess, resultStatus)` —— **1 表示支付宝渠道**；resultStatus 9000=成功（AliPayResult.isSuccess，AliPayResult.java:39-41）。
- 渠道枚举（JS 侧 main-scene）：`wxpay_app` / `wxpay_native` / `alipay`（支付宝只有 app 支付）+ `APPLE`（iOS 内购）、常量 `ALIPAY_APP` / `WEICAT_NATIVE`(拼写错误的 WECHAT_NATIVE)（bc/main-scene_strings.txt 偏移 25023/13891/1706/9275）。
- 其它支付渠道：**无**。Java 层没有银联/UnionPay/IAB（Google Play Billing）代码；`com.google.android.games` 只有 paddleboat（手柄输入库，AppActivity 仅借用其振动 flag 常量）。iOS 侧为 StoreKit 内购（见 §8）。
- 服务端订单接口（JS 调用）：`pay/wxpay/apppay`、`pay/wxpay/nativepay`、`pay/wxpay/qrcode`、`pay/wxpay/order/status`、`pay/alipay/apppay`（bc/common-bundle_strings.txt 164937/149681/113809/165969/172477）。

---

## 4. 语音（ASR）

- **SDK 是华为 HMS ML Kit 语音识别（ml-computer-voice-asr 3.7.0.301）**，不是讯飞/百度。证据：
  - `jadx_out/sources/com/cocos/voice/AsrOnlineAnalyse.java:13-16`（import MLAsrRecognizer/MLAsrListener/MLApplication）
  - Manifest meta-data `com.huawei.hms:ml-computer-voice-asr=3.7.0.301`
  - assets/kpms-mlkit/ 下 asr_sdk 开源声明 XML
- 封装类 `com.cocos.voice.AsrOnlineAnalyse`（194 行）：
  - `initAsr(String apiKey)`：检查 RECORD_AUDIO → 回 JS `tnt.game.asr.onInitAsrStatus(0/1/2/3/4/9)`（见对照表），并 `MLApplication.getInstance().setApiKey(str)` —— **API Key 由 JS 传入（JS 侧常量 `HW_API_KEY`，bc/common-bundle_strings.txt 偏移 155733），AGC appid=113800301**。
  - `callAsr(int type)`：type==2 才真启动：`MLAsrRecognizer.createAsrRecognizer` + Intent(`android.speech.action.RECOGNIZE_SPEECH`) `LANGUAGE=zh-CN`、`FEATURE=11(FEATURE_WORDFLUX 流式)`（AsrOnlineAnalyse.java:135-146）。type==0/1 是假识别（`callAsrFake`，纯 UI 演示模式）。
  - `Destroy()`：释放 recognizer。
  - 权限结果映射：`onRequestPermissionsResult` → 2=用户授予、3=可再问、1=永久拒绝（179-204）。
- native 侧配套：`lib/arm64-v8a/libml-vadenergy.so` = HMS ML ASR 的能量 VAD 检测（导出 `Java_com_huawei_hms_mlsdk_asr_energy_NativeVadDetector_detect/init/release`）。
- JS 侧消费（bc/common-bundle_strings.txt 71470 附近 + cage.bin 运行时标识符）：`Asr` 模块常量 `STATE_PERMISSION_SYS_GRANTED/SYS_DENIED/USER_GRANTED/USER_DENIED/EXCEPTION/SYS_APPLY/NO_NETWORK/WAITING`、`ASR_RESULT`、`AsrEventType`；UI 是 `AsrPanel`（common-bundle#prefabs/AsrPanel）+ `UIAsrResultDialog`（t2bundle）；结果经事件 `asr-result` 分发到场景（t2bundle 内 `onAsrResult`/`onAsrResultNew`，训练场景在回答后调 `exitAsr`）。

---

## 5. 其它 SDK

| 类别 | 结论 | 证据 |
|---|---|---|
| 推送 | **无**（无 JPush/个推/FCM/华为 Push kit） | jadx_out 无相关包；Manifest 无 push service/receiver |
| 崩溃统计 | **无第三方**（无 Bugly/Bugsnag/Tinker） | jadx_out 无相关包；仅系统默认 |
| 广告 | **无**（无穿山甲/GroMore/AdMob） | jadx_out 无广告 SDK 包 |
| 统计埋点 | **仅华为 HiAnalytics（HMS hatool 6.6.0.300，随 HMS base 引入，供 HMS 内部上报）**，无业务级埋点 SDK（无 Umeng/数数/Sensors） | apk_extracted/HMSCore-hatool.properties；com/huawei/hms/support/hianalytics/ |
| AGConnect | agconnect-core 1.7.0.300（Provider 初始化 + ServiceDiscovery），仅支撑 ML Kit 鉴权，未见业务使用 | apk_extracted/agconnect-core.properties |
| 微信 OpenSDK | 见 §2 | com/tencent/mm/opensdk |
| 支付宝 SDK | alipay-sdk 15.x（com/alipay/sdk + com/alipay/android + apmobilesecuritysdk 设备指纹） | jadx_out/sources/com/alipay/ |
| HMS base | 6.6.0.300（network-grs、availableupdate 等属性文件） | apk_extracted/HMSCore-*.properties |
| 游戏手柄 | paddleboat（Google Play Games Controller，引擎自带，业务未用） | com/google/android/games/paddleboat；AppActivity.java:24 |
| 网络 | okhttp3 4.x（Http1ExchangeCodec 可证）+ gson | jadx_out/sources/okhttp3、com/google/gson |
| 渠道标志 | 无 channel/渠道 meta-data；单包 | Manifest + resources.arsc |
| 隐私/合规 | 协议 URL 硬编码 JS：aidekids.com/{android,ios}-privacy.html、aidekids-eula.html、disclaimer.html、msa.html | bc/main-scene_strings.txt 17787/25699/19103/10767/24199 |

---

## 6. JSB 桥接清单（JS ↔ Java 对照表）

### 6.1 桥接通道（三条）
1. **`jsb.JavaScriptJavaBridge.callStaticMethod(className, method, sig, args...)`**：JS→Java 同步调用，底层 `CocosJavascriptJavaBridge`（native 侧 `JavaScriptJavaBridge_callStaticMethod`，libcocos.so 符号已确认）。业务集中在 `common-bundle` 的 `Platform` 模块（bc/common-bundle.bin 偏移 97815 处引用全局 `jsb`，99475 处 `callStaticMethod`）。
2. **`CocosJavascriptJavaBridge.evalString(js)`**：Java→JS，在游戏线程执行 JS 片段（用于回调）。
3. **`JsbBridge` / `jsbBridgeWrapper`**：通用事件桥（`ScriptNativeBridge.sendToNative` / `addNativeEventListener` / `dispatchEventToNative`），本包 JS 中仅框架层引用（common-bundle 字符串表 jsbBridgeWrapper/__JsbBridgeWrapper），业务未注册自定义事件——业务回调全走 evalString。

### 6.2 JS → Java 调用（Platform 模块封装，目标类统一为 `com/cocos/game/AppActivity`）
| JS 接口名（Platform/IOSNative 模块） | Java 类.方法 | 功能 | 证据 |
|---|---|---|---|
| `initAsr(apiKey)` | AppActivity.initAsr(String) | 初始化华为 ASR + 动态申请录音权限 | bc/common-bundle_strings.txt:156325；AppActivity.java:97-99 |
| `callAsr(type)` | AppActivity.callAsr(int) | 启动语音识别（2=真识别） | :296；AppActivity.java:78-80 |
| `callAsrFake()` | —（JS 本地假识别） | 演示模式 | bc/common-bundle_strings.txt:150605 |
| `exitAsr()` / `isInitAsr` / `isCallAsrMe` / `isAsrRuning` | —（JS 状态管理） | 结束/状态查询 | :155805/77465(字符串表)/77401 |
| `isWeChatInstalled()` | AppActivity.isWeChatInstalled() → IWXAPI.isWXAppInstalled | 微信是否安装 | :171477；AppActivity.java:110-112 |
| `isAlipayInstalled()` | AppActivity.isAlipayInstalled() → PackageManager | 支付宝是否安装 | :165297；AppActivity.java:101-108 |
| `weixinLogin()` | AppActivity.weixinLogin(String) → WXApp.sendAuthReq() | 拉起微信 OAuth | :169045；AppActivity.java:146-148 |
| `sendWXPayReq(json)` | AppActivity.sendWXPayReq(String) → WXPayReq.parsePayReq → WXPay.sendReq | 微信支付（JSON 七字段） | :168341；AppActivity.java:138-144 |
| `sendAliPayReq(orderStr)` | AppActivity.sendAliPayReq(String) → AliPay.sendReq | 支付宝支付 | :173793；AppActivity.java:134-136 |
| `openAppInMarket()` | AppActivity.openAppInMarket() → market://details?id + 浏览器兜底 sj.qq.com/appdetail | 应用商店评分/详情 | :166249；AppActivity.java:114-132 |
| `openAppStore()` | （iOS 侧同接口；Android 无实现） | 商店跳转 | bc/common-bundle_strings.txt:160457 |
| `getAppVersionCode()` | AppActivity.getAppVersionCode() | 版本号(int) | :156441；AppActivity.java:89-91 |
| `getAppVersionName()` | AppActivity.getAppVersionName() | 版本名 | :159785；AppActivity.java:93-95 |
| `getVersion()/getVersionName()/getVersionCode()` | Platform 层再封装（ClientVersion 模块） | 版本信息缓存 | :168541/157497/157569 |
| `callMethod("sendWXPayReq", ...)` | AppActivity.callMethod → 恒返回 "OK"/"Unknown" | 兼容旧接口的探针（未真正分发） | AppActivity.java:82-87 |
| `share` | **无 Java 实现**（占位） | 分享（未接入） | :170781 |
| JNI 签名（callStaticMethod 用） | `(Ljava/lang/String;)V`、`()Z`、`()I`、`()V`、`()Ljava/lang/String;`、`(I)V` | 与上表方法一一对应 | bc/common-bundle_strings.txt:151921/153301/160989/162589/164069/165569 |

### 6.3 Java → JS 回调（evalString，游戏线程）
| JS 全局函数（命名空间 tnt.game.asr） | 触发点 | 参数含义 | 证据 |
|---|---|---|---|
| `onInitAsrStatus(code)` | initAsr 各分支 | 0=已授权就绪；9=无权限(已弹申请)；4=异常；2=权限授予(申请回调)；3=可再次询问；1=永久拒绝 | AsrOnlineAnalyse.java:155/162/171/185/192/199 |
| `onStartListening()` | MLAsrListener.onStartListening | 开始收音 | :93 |
| `onStartingOfSpeech()` | MLAsrListener.onStartingOfSpeech | 检测到开始说话 | :104 |
| `onRecognizingResults(text)` | onRecognizingResults | 流式中间结果 | :41 |
| `onResults(text)` | onResults | 最终识别文本 | :46 |
| `onState(state, text)` | onState | 识别状态变化 | :51 |
| `onError(code, msg)` | onError | 错误码/描述 | :36 |
| `apppayResult(channel, success, payload)` | 微信/支付宝支付回调 | channel 0=微信(微信 success→isSuccess(), payload=message)；1=支付宝(仅成功时回调, payload=resultStatus) | AppActivity.java:41/62 |

### 6.4 JS 引擎层桥接面（libcocos.so 注册，业务可用的通用能力）
`CocosHelper`（剪贴板 copyTextToClipboard/getBatteryLevel/getNetworkType/getDeviceModel/getSystemVersion/openURL/vibrate/setKeepScreenOn/getAppSignSha256 等，CocosHelper.java:150-496）、`CocosDownloader`（下载）、`CocosVideoHelper`（`_createVideoView/_setVideoURL/_startVideo...` → `nativeExecuteVideoCallback`，CocosVideoHelper.java:205-369）、`CocosWebView`/`CocosWebViewHelper`、`CocosEditBoxActivity`（软键盘 `onKeyboardInputNative/onKeyboardCompleteNative/onKeyboardConfirmNative`，CocosEditBoxActivity.java:478-494）、`CocosLocalStorage`（getItem/setItem/...）、`CocosSensorHandler`（加速度计）、`CocosAudioFocusManager`（nativeSetAudioVolumeFactor）、`CocosWebSocket`、`CanvasRenderingContext2DImpl`、`jsb.device/jsb.fileUtils/jsb.AssetsManager`（engine-adapter.js 暴露 13 个 jsb.* API）。

---

## 7. lib/ 下 .so 清单（仅 arm64-v8a，无 32 位）

| .so | 大小 | 用途 | 证据 |
|---|---|---|---|
| libcocos.so | 28,458,368 B | Cocos Creator 3.8.2 引擎全量（渲染/物理/JS 虚拟机/JSB 注册表/XXTEA 解密）。含 `Java_com_cocos_lib_JsbBridge_nativeSendToScript`、`Java_com_cocos_lib_CocosJavascriptJavaBridge_evalString`、`ScriptNativeBridge_sendToNative/setCallback/getCallback`、`JavaScriptJavaBridge_callStaticMethod` 等导出 | apk_extracted/lib/arm64-v8a/；.so 字符串 0x148984 附近 |
| libEGL.so | 9,448 B | Android 官方 EGL 封装（Android NDK r433403 clang 13.0.2 编译，GameActivity 引入），非业务代码 | .so 字符串含 toolchain 版本 |
| libml-vadenergy.so | 215,264 B | 华为 ML ASR 能量 VAD（`NativeVadDetector` detect/init/release） | 导出符号 |

---

## 8. iOS 线索（由 Android 侧反推 iOS 接口面）

- JS 层存在独立 `IOSNative` 模块：`chunks:///_virtual/IOSNative.ts`、`./IOSNative.ts`、标识符 `IOSNative`、属性 `iosNative`、`isIOS`（bc/common-bundle_strings.txt 72823/625/58758/77352、main-scene 28123；运行时内存 memdump/cage.bin 三处命中）。
- Android 的 `Platform` 模块同一套接口在 iOS 分支走 `iosNative`：`platform.game / iosNative` 紧邻出现（bc/common-bundle.bin 偏移 10563/10716/10732/10750）；main-scene 的 `wechatNativePay/wechatAppPay/alipayAppPay` 在 iOS 上不启用（微信/支付宝拉不起）。
- 可推断的 iOS 侧接口面（与 Android Platform 同名）：
  1. **StoreKit 内购**：`requestAppleStoreProducts`、`responseAppleStoreProducts`、`configureStore`、`purchaseProduct(productId)`、`requestProducts`、`APPLE` 渠道枚举、商品/订单同步走服务端 `user/v2/products`（bc/main-scene_strings.txt 6163/1026/386/5451/20303/196836）。
  2. **`openAppStore()`**：跳 App Store 评分页（Android 对应 openAppInMarket）。
  3. **语音**：`initAsr/callAsr/exitAsr` 系列在 iOS 由原生（iOS 端应为另一套识别引擎，华为 ML Kit 无 iOS 版；接口名保持一致，回调同为 `tnt.game.asr.*`）。
  4. **`share`**：iOS 侧可能实现系统分享（Android 未接）。
  5. `getAppVersionCode/getAppVersionName/getDeviceUuid`（DeviceUuid 类，common-bundle 字符串表 164149）——iOS 侧对应 IDFV 类实现。
- iOS 的支付渠道枚举里没有微信/支付宝 → **iOS 版会员购买只走 Apple IAP**，Android 版只有微信+支付宝（无 IAB）。

---

## 9. 附属情报（与桥接相关的服务端接口全景）

- 用户：`user/v2/login`、`user/v2/auto-login`、`user/v2/register`(+`-verify-code`)、`user/v2/reset-password`、`user/v2/passowrd-verify-code`(拼写如此)、`user/v2/refresh-member-state`、`user/v2/delete-accounts`、`user/v2/products`（bc/common-bundle_strings.txt 163505/153765/134306/173677；main-scene 3911/153569/161933/196836）
- 训练资源：`{courseId}/getsceneres`、`{courseId}/getroundres`（t2bundle 内 67 对，覆盖 101-503/601-609/701-717）
- 音频：`user/audio`（common-bundle 151109）
- XOR 混淆 HTTP：ServerHelper 有 `_xorKey` 字段（common-bundle 字符串表 111906），请求/响应可能带异或混淆
- 版本热更：`version-check`（代码情报报告.md 已录）、ClientVersion/UpdatePanel/UIUpdateDialog、forceUpdate
