// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => 'Speakly';

  @override
  String get navHome => '首页';

  @override
  String get navShortcuts => '快捷键';

  @override
  String get navLanguages => '语言';

  @override
  String get navSettings => '设置';

  @override
  String get askGensparkOpened => 'Ask Genspark（双击触发）';

  @override
  String get floatBarReady => '就绪';

  @override
  String get floatBarOpening => '正在开启…';

  @override
  String get floatBarListening => '正在聆听';

  @override
  String get floatBarThinking => '思考中…';

  @override
  String get floatBarInserted => '已插入';

  @override
  String get floatBarCopied => '已复制，请粘贴到需要的位置';

  @override
  String get floatBarCancelled => '已取消';

  @override
  String get floatBarError => '出错了';

  @override
  String floatBarSemantics(String label) {
    return '悬浮条：$label';
  }

  @override
  String get homeTitle => '听写';

  @override
  String homeHint(String key) {
    return '按住 $key（或下方按钮）开始听写，松开即插入文字。';
  }

  @override
  String get holdToTalk => '按住说话';

  @override
  String get handsFree => '免按模式';

  @override
  String get stopHandsFree => '停止免按模式';

  @override
  String get cancel => '取消';

  @override
  String get save => '保存';

  @override
  String get resultCardSubtitle => '无法输入到当前应用，文字已复制到剪贴板。';

  @override
  String get history => '历史记录';

  @override
  String get historyEmpty => '还没有听写记录。';

  @override
  String nativeHotkeyPrefix(String id) {
    return '原生热键前缀：$id';
  }

  @override
  String get shortcutsTitle => '快捷键';

  @override
  String get fnSuppressed => 'Fn 键已用于听写，系统的 Fn 功能（表情/听写）将被屏蔽。';

  @override
  String get addShortcut => '添加';

  @override
  String get shortcutRejected => '该快捷键不可用';

  @override
  String get recordPrompt => '请按下新的快捷键组合';

  @override
  String get shortcutAvailable => '可以使用';

  @override
  String get validationEmpty => '请至少按下一个键';

  @override
  String get validationSystemConflict => '该快捷键与系统快捷键冲突或已被保留';

  @override
  String validationInternalConflict(String mode) {
    return '该快捷键与 [$mode] 冲突';
  }

  @override
  String get featureDictation => '听写';

  @override
  String get featureHandsFree => '免按模式';

  @override
  String get featureHandsFreeNoWake => '免按模式（无唤醒）';

  @override
  String get featureScreenQuery => '屏幕问答';

  @override
  String get featureClipboardPanel => '剪贴板面板';

  @override
  String get featureScreenshot => '截图';

  @override
  String get featureScrollCapture => '滚动截图';

  @override
  String get featureScreenRecording => '录屏';

  @override
  String get featureTranslatePopup => '划词翻译（弹窗）';

  @override
  String get featureTranslateReplace => '划词翻译（替换）';

  @override
  String get mouseLeft => '鼠标左键';

  @override
  String get mouseRight => '鼠标右键';

  @override
  String get mouseMiddle => '鼠标中键';

  @override
  String get mouseBack => '鼠标后退键';

  @override
  String get mouseForward => '鼠标前进键';

  @override
  String mouseButtonN(String index) {
    return '鼠标按键 $index';
  }

  @override
  String get languagesTitle => '语言';

  @override
  String get outputSpelling => '输出拼写';

  @override
  String get followSystem => '跟随系统';

  @override
  String get chooseManually => '手动选择';

  @override
  String get languageEnglish => '英语';

  @override
  String get languageChinese => '中文';

  @override
  String variantFromLocale(String locale, String variant) {
    return '系统区域 $locale → $variant';
  }

  @override
  String spokenLanguagesTitle(int count) {
    return '我使用的语言（$count）';
  }

  @override
  String get settingsTitle => '设置';

  @override
  String get interfaceLanguage => '界面语言';

  @override
  String get dictationMode => '听写模式';

  @override
  String get modePolish => 'AI 润色';

  @override
  String get modePolishDesc => '去除口头禅并整理格式（formatLevel 1）';

  @override
  String get modeFaithful => '原样输出';

  @override
  String get modeFaithfulDesc => '按你说的原话插入（formatLevel 0）';

  @override
  String get showLiveTranscript => '听写时显示实时转写';

  @override
  String get dictationEnabled => '启用听写';

  @override
  String get agentModeSetting => '双击打开 Ask Genspark';

  @override
  String get audarSection => 'Audar 语音服务';

  @override
  String get audarApiBase => 'Audar API 地址（https://…）';

  @override
  String get audarLanguage => '识别语言，如 zh（留空自动识别）';

  @override
  String get audarSignedOut => '未登录 Audar';

  @override
  String get audarSignIn => '登录';

  @override
  String get audarSigningIn => '请在浏览器中完成登录…';

  @override
  String get audarCancel => '取消';

  @override
  String audarSignedInAs(String name) {
    return '已登录：$name';
  }

  @override
  String audarBalance(String amount) {
    return '余额：$amount';
  }

  @override
  String get audarSignOut => '退出登录';

  @override
  String audarSignInFailed(String reason) {
    return 'Audar 登录失败：$reason';
  }

  @override
  String get audarSessionExpired => 'Audar 登录已过期，请重新登录。';

  @override
  String get errNoAudio => '声音太小，请大声一点再试一次。';

  @override
  String get errCancelledByUser => '已由用户取消';

  @override
  String get errCancelledBySystem => '已被系统取消';

  @override
  String get errRecognitionFailed => '语音识别失败';

  @override
  String get errAuthFailed => '认证失败，请重新登录。';

  @override
  String get errConnectionFailed => '连接失败';

  @override
  String get errConnectionTimeout => '网络错误，请重试';

  @override
  String get errNetwork => '网络错误';

  @override
  String get errQuotaExceeded => '使用额度已用完，请升级套餐或等待额度重置。';

  @override
  String get errInternal => '内部错误，请重试';

  @override
  String get navLogs => '日志';

  @override
  String get logsTitle => '日志';

  @override
  String get logsCopy => '全部复制';

  @override
  String get logsCopied => '日志已复制到剪贴板';

  @override
  String get logsOpenFolder => '打开日志目录';

  @override
  String get logsClear => '清空';

  @override
  String get logsEmpty => '暂无日志';

  @override
  String logsLocation(String path) {
    return '日志文件：$path';
  }

  @override
  String get permissionsSection => '权限';

  @override
  String get permissionsDescription => '未授权时，语音输入、会议录音、结果插入都将无法正常工作。';

  @override
  String get permissionsRefresh => '刷新';

  @override
  String get permMicrophoneTitle => '麦克风';

  @override
  String get permMicrophoneDesc => '语音输入的核心权限。未授权时应用无法接收你的语音。';

  @override
  String get permAccessibilityTitle => '辅助功能';

  @override
  String get permAccessibilityDesc =>
      '用于把语音转写结果插入到目标应用，并在输入过程中读取该应用的上下文。未授权时转写文字无法落到其他 App。';

  @override
  String get permSystemAudioTitle => '系统音频';

  @override
  String get permSystemAudioDesc =>
      'Meeting 场景下录制其他参会人声音（Zoom、Meet、Teams、飞书、腾讯会议）。未授权时会议录音只能听到你自己。';

  @override
  String get permScreenRecordingTitle => '屏幕录制';

  @override
  String get permScreenRecordingDesc =>
      '可选。启用屏幕内容感知相关功能。不授予也不影响使用，仅在你需要基于屏幕的辅助能力时再开启。';

  @override
  String get permStatusGranted => '已授权';

  @override
  String get permStatusDenied => '已拒绝';

  @override
  String get permStatusNotDetermined => '未授权';

  @override
  String get permStatusUnknown => '未知';

  @override
  String get permActionGrant => '授予权限';

  @override
  String get permActionOpenSettings => '打开系统设置';

  @override
  String get bannerMicNotDetermined => '需要麦克风权限以进行语音输入';

  @override
  String get bannerMicDenied => '麦克风权限已被拒绝，请在系统设置中启用';

  @override
  String get bannerMicRestricted => '麦克风权限受限（家长控制或企业策略），请联系管理员';

  @override
  String get bannerNativeModule => '原生模块错误。';

  @override
  String get bannerGrant => '授予权限';

  @override
  String get bannerOpenSettings => '打开系统设置';

  @override
  String get bannerAccessibility => '辅助功能权限';

  @override
  String dragHelperInstruction(String app, String permission) {
    return '将 $app 拖到上方列表中即可允许$permission';
  }

  @override
  String dragHelperAfterHint(String app) {
    return '然后打开开关。macOS 可能会要求你退出并重新打开 $app。';
  }

  @override
  String get dragHelperDragLabel => '拖动';

  @override
  String get dragHelperClose => '关闭';

  @override
  String get permDiagTitle => 'macOS 可能无法给当前构建授予任何权限';

  @override
  String permDiagResponsible(String app) {
    return '由 $app 启动（例如 flutter run）：macOS 检查的是 $app 的权限，而不是 Speakly 的。请给 $app 授权，或在 Finder 中打开构建出的 Speakly.app，再用 flutter attach 连接。';
  }

  @override
  String get permDiagAdHoc =>
      '使用临时（ad-hoc）签名：每次重新构建签名都会变化，之前的授权会失效。请在列表中移除 Speakly（−）后重新添加，或改用开发者团队签名。';

  @override
  String get permDiagSandboxed =>
      '运行在 App 沙盒中：macOS 不会把沙盒应用加入辅助功能列表，沙盒应用也无法向其他应用输入文字。请去掉 com.apple.security.app-sandbox 后重新构建。';

  @override
  String permDiagBundle(String path) {
    return '应用位置：$path';
  }

  @override
  String get trayShowWindow => '显示窗口';

  @override
  String get trayHideWindow => '隐藏窗口';

  @override
  String get trayOpenSettings => '打开设置';

  @override
  String get trayQuit => '退出 Speakly';

  @override
  String get trayTooltip => 'Speakly - AI 语音助手';

  @override
  String get homeHotkeyInactive =>
      '全局快捷键尚未生效：请在“系统设置 › 隐私与安全性 › 辅助功能”中允许 Speakly。';

  @override
  String get trayMicrophone => '选择麦克风';

  @override
  String get trayMicAutoDetect => '自动选择';

  @override
  String get trayMicDefault => '默认';

  @override
  String get trayNoMicDevices => '没有麦克风设备';

  @override
  String trayTimeSaved(String minutes) {
    return '节省时间: $minutes 分钟';
  }

  @override
  String trayWordCount(String count) {
    return '字数统计: $count 字';
  }

  @override
  String trayVersion(String version) {
    return '版本 $version';
  }

  @override
  String get trayHintTitle => '应用已在后台运行';

  @override
  String get trayHintDescription => '为节省菜单栏空间，窗口已隐藏。点击菜单栏图标可重新打开。';

  @override
  String get trayHintSettingsHint => '可在设置中修改此行为。';

  @override
  String get trayHintDismiss => '知道了';

  @override
  String get settingsAutoHideDock => '关闭窗口时自动隐藏 Dock 图标';

  @override
  String get settingsAutoHideDockHint =>
      '隐藏 Dock 图标后，仅能通过菜单栏图标访问应用。如果菜单栏图标不可见，请在系统设置中手动开启。';

  @override
  String get homeHeroLead => '放下键盘，只需';

  @override
  String get homeTryIt => '在这里试试';

  @override
  String get homeTryItHint => '按住按钮说话，松开后文字会插入到光标所在位置。';

  @override
  String get statTimeSaved => '节省时间';

  @override
  String get statWordCount => '字数统计';

  @override
  String get statSessions => '听写次数';

  @override
  String get statUnitMin => '分钟';

  @override
  String get statUnitWords => '字';

  @override
  String get copy => '复制';

  @override
  String get copied => '已复制';

  @override
  String get settingsGeneral => '通用';

  @override
  String get settingsSubtitle => '界面、听写行为、系统权限与语音账户。';

  @override
  String get shortcutsSubtitle => '点击快捷键可重新录制，每个功能最多三个。';

  @override
  String get shortcutsGroupVoice => '语音输入';

  @override
  String get shortcutsGroupClipboard => '剪贴板';

  @override
  String get shortcutsGroupTranslation => '翻译';

  @override
  String get languagesSubtitle => '你说哪些语言，以及输出文字的拼写方式。';

  @override
  String get logsSubtitle => '最近的诊断记录，最新的在最上面。';

  @override
  String get recordHint => '同时按下按键，然后松开';
}

/// The translations for Chinese, using the Han script (`zh_Hant`).
class AppLocalizationsZhHant extends AppLocalizationsZh {
  AppLocalizationsZhHant() : super('zh_Hant');

  @override
  String get appTitle => 'Speakly';

  @override
  String get navHome => '首頁';

  @override
  String get navShortcuts => '快捷鍵';

  @override
  String get navLanguages => '語言';

  @override
  String get navSettings => '設定';

  @override
  String get askGensparkOpened => 'Ask Genspark（按兩下觸發）';

  @override
  String get floatBarReady => '就緒';

  @override
  String get floatBarOpening => '正在開啟…';

  @override
  String get floatBarListening => '正在聆聽';

  @override
  String get floatBarThinking => '思考中…';

  @override
  String get floatBarInserted => '已插入';

  @override
  String get floatBarCopied => '已複製，請貼上到需要的位置';

  @override
  String get floatBarCancelled => '已取消';

  @override
  String get floatBarError => '發生錯誤';

  @override
  String floatBarSemantics(String label) {
    return '懸浮列：$label';
  }

  @override
  String get homeTitle => '聽寫';

  @override
  String homeHint(String key) {
    return '按住 $key（或下方按鈕）開始聽寫，放開即插入文字。';
  }

  @override
  String get holdToTalk => '按住說話';

  @override
  String get handsFree => '免按模式';

  @override
  String get stopHandsFree => '停止免按模式';

  @override
  String get cancel => '取消';

  @override
  String get save => '儲存';

  @override
  String get resultCardSubtitle => '無法輸入到目前的應用程式，文字已複製到剪貼簿。';

  @override
  String get history => '歷史紀錄';

  @override
  String get historyEmpty => '還沒有聽寫紀錄。';

  @override
  String nativeHotkeyPrefix(String id) {
    return '原生熱鍵前綴：$id';
  }

  @override
  String get shortcutsTitle => '快捷鍵';

  @override
  String get fnSuppressed => 'Fn 鍵已用於聽寫，系統的 Fn 功能（表情符號/聽寫）將被停用。';

  @override
  String get addShortcut => '新增';

  @override
  String get shortcutRejected => '此快捷鍵無法使用';

  @override
  String get recordPrompt => '請按下新的快捷鍵組合';

  @override
  String get shortcutAvailable => '可以使用';

  @override
  String get validationEmpty => '請至少按下一個鍵';

  @override
  String get validationSystemConflict => '此快捷鍵與系統快捷鍵衝突或已被保留';

  @override
  String validationInternalConflict(String mode) {
    return '此快捷鍵與 [$mode] 衝突';
  }

  @override
  String get featureDictation => '聽寫';

  @override
  String get featureHandsFree => '免按模式';

  @override
  String get featureHandsFreeNoWake => '免按模式（無喚醒）';

  @override
  String get featureScreenQuery => '螢幕問答';

  @override
  String get featureClipboardPanel => '剪貼簿面板';

  @override
  String get featureScreenshot => '螢幕截圖';

  @override
  String get featureScrollCapture => '捲動截圖';

  @override
  String get featureScreenRecording => '螢幕錄影';

  @override
  String get featureTranslatePopup => '選取翻譯（彈出視窗）';

  @override
  String get featureTranslateReplace => '選取翻譯（取代）';

  @override
  String get mouseLeft => '滑鼠左鍵';

  @override
  String get mouseRight => '滑鼠右鍵';

  @override
  String get mouseMiddle => '滑鼠中鍵';

  @override
  String get mouseBack => '滑鼠上一頁鍵';

  @override
  String get mouseForward => '滑鼠下一頁鍵';

  @override
  String mouseButtonN(String index) {
    return '滑鼠按鍵 $index';
  }

  @override
  String get languagesTitle => '語言';

  @override
  String get outputSpelling => '輸出拼寫';

  @override
  String get followSystem => '跟隨系統';

  @override
  String get chooseManually => '手動選擇';

  @override
  String get languageEnglish => '英文';

  @override
  String get languageChinese => '中文';

  @override
  String variantFromLocale(String locale, String variant) {
    return '系統地區 $locale → $variant';
  }

  @override
  String spokenLanguagesTitle(int count) {
    return '我使用的語言（$count）';
  }

  @override
  String get settingsTitle => '設定';

  @override
  String get interfaceLanguage => '介面語言';

  @override
  String get dictationMode => '聽寫模式';

  @override
  String get modePolish => 'AI 潤飾';

  @override
  String get modePolishDesc => '去除贅詞並整理格式（formatLevel 1）';

  @override
  String get modeFaithful => '原樣輸出';

  @override
  String get modeFaithfulDesc => '照你說的原話插入（formatLevel 0）';

  @override
  String get showLiveTranscript => '聽寫時顯示即時轉寫';

  @override
  String get dictationEnabled => '啟用聽寫';

  @override
  String get agentModeSetting => '按兩下開啟 Ask Genspark';

  @override
  String get audarSection => 'Audar 語音服務';

  @override
  String get audarApiBase => 'Audar API 位址（https://…）';

  @override
  String get audarLanguage => '辨識語言，如 zh（留空自動辨識）';

  @override
  String get audarSignedOut => '未登入 Audar';

  @override
  String get audarSignIn => '登入';

  @override
  String get audarSigningIn => '請在瀏覽器中完成登入…';

  @override
  String get audarCancel => '取消';

  @override
  String audarSignedInAs(String name) {
    return '已登入：$name';
  }

  @override
  String audarBalance(String amount) {
    return '餘額：$amount';
  }

  @override
  String get audarSignOut => '登出';

  @override
  String audarSignInFailed(String reason) {
    return 'Audar 登入失敗：$reason';
  }

  @override
  String get audarSessionExpired => 'Audar 登入已過期，請重新登入。';

  @override
  String get errNoAudio => '聲音太小，請大聲一點再試一次。';

  @override
  String get errCancelledByUser => '已由使用者取消';

  @override
  String get errCancelledBySystem => '已被系統取消';

  @override
  String get errRecognitionFailed => '語音辨識失敗';

  @override
  String get errAuthFailed => '驗證失敗，請重新登入。';

  @override
  String get errConnectionFailed => '連線失敗';

  @override
  String get errConnectionTimeout => '網路錯誤，請重試';

  @override
  String get errNetwork => '網路錯誤';

  @override
  String get errQuotaExceeded => '使用額度已用完，請升級方案或等待額度重設。';

  @override
  String get errInternal => '內部錯誤，請重試';

  @override
  String get navLogs => '日誌';

  @override
  String get logsTitle => '日誌';

  @override
  String get logsCopy => '全部複製';

  @override
  String get logsCopied => '日誌已複製到剪貼簿';

  @override
  String get logsOpenFolder => '開啟日誌資料夾';

  @override
  String get logsClear => '清除';

  @override
  String get logsEmpty => '尚無日誌';

  @override
  String logsLocation(String path) {
    return '日誌檔案：$path';
  }

  @override
  String get permissionsSection => '權限';

  @override
  String get permissionsDescription => '未授權時，語音輸入、會議錄音、結果插入都將無法正常運作。';

  @override
  String get permissionsRefresh => '重新整理';

  @override
  String get permMicrophoneTitle => '麥克風';

  @override
  String get permMicrophoneDesc => '語音輸入的核心權限。未授權時應用無法接收你的語音。';

  @override
  String get permAccessibilityTitle => '輔助使用';

  @override
  String get permAccessibilityDesc =>
      '用於把語音轉寫結果插入到目標應用，並在輸入過程中讀取該應用的上下文。未授權時轉寫文字無法落到其他 App。';

  @override
  String get permSystemAudioTitle => '系統音訊';

  @override
  String get permSystemAudioDesc =>
      'Meeting 場景下錄製其他參會人聲音（Zoom、Meet、Teams、飛書、騰訊會議）。未授權時會議錄音只能聽到你自己。';

  @override
  String get permScreenRecordingTitle => '螢幕錄製';

  @override
  String get permScreenRecordingDesc =>
      '選用。啟用螢幕內容感知相關功能。不授予也不影響使用，僅在你需要基於螢幕的輔助能力時再開啟。';

  @override
  String get permStatusGranted => '已授權';

  @override
  String get permStatusDenied => '已拒絕';

  @override
  String get permStatusNotDetermined => '未授權';

  @override
  String get permStatusUnknown => '未知';

  @override
  String get permActionGrant => '授予權限';

  @override
  String get permActionOpenSettings => '開啟系統設定';

  @override
  String get bannerMicNotDetermined => '需要麥克風權限以進行語音輸入';

  @override
  String get bannerMicDenied => '麥克風權限已被拒絕，請在系統設定中啟用';

  @override
  String get bannerMicRestricted => '麥克風權限受限（家長控制或企業政策），請聯絡管理員';

  @override
  String get bannerNativeModule => '原生模組錯誤。';

  @override
  String get bannerGrant => '授予權限';

  @override
  String get bannerOpenSettings => '開啟系統設定';

  @override
  String get bannerAccessibility => '輔助使用權限';

  @override
  String dragHelperInstruction(String app, String permission) {
    return '將 $app 拖曳到上方列表中即可允許$permission';
  }

  @override
  String dragHelperAfterHint(String app) {
    return '然後開啟開關。macOS 可能會要求你結束並重新開啟 $app。';
  }

  @override
  String get dragHelperDragLabel => '拖曳';

  @override
  String get dragHelperClose => '關閉';

  @override
  String get permDiagTitle => 'macOS 可能無法授予目前的建置任何權限';

  @override
  String permDiagResponsible(String app) {
    return '由 $app 啟動（例如 flutter run）：macOS 檢查的是 $app 的權限，而不是 Speakly 的。請授權給 $app，或在 Finder 中開啟建置出的 Speakly.app，再用 flutter attach 連線。';
  }

  @override
  String get permDiagAdHoc =>
      '使用臨時（ad-hoc）簽章：每次重新建置簽章都會改變，先前的授權會失效。請在列表中移除 Speakly（−）後重新加入，或改用開發者團隊簽章。';

  @override
  String get permDiagSandboxed =>
      '在 App 沙盒中執行：macOS 不會把沙盒應用程式加入輔助使用列表，沙盒應用程式也無法向其他應用程式輸入文字。請移除 com.apple.security.app-sandbox 後重新建置。';

  @override
  String permDiagBundle(String path) {
    return '應用程式位置：$path';
  }

  @override
  String get trayShowWindow => '顯示視窗';

  @override
  String get trayHideWindow => '隱藏視窗';

  @override
  String get trayOpenSettings => '開啟設定';

  @override
  String get trayQuit => '結束 Speakly';

  @override
  String get trayTooltip => 'Speakly - AI 語音助手';

  @override
  String get homeHotkeyInactive =>
      '全域快速鍵尚未生效：請在「系統設定 › 隱私權與安全性 › 輔助使用」中允許 Speakly。';

  @override
  String get trayMicrophone => '選擇麥克風';

  @override
  String get trayMicAutoDetect => '自動選擇';

  @override
  String get trayMicDefault => '預設';

  @override
  String get trayNoMicDevices => '沒有麥克風裝置';

  @override
  String trayTimeSaved(String minutes) {
    return '節省時間: $minutes 分鐘';
  }

  @override
  String trayWordCount(String count) {
    return '字數統計: $count 字';
  }

  @override
  String trayVersion(String version) {
    return '版本 $version';
  }

  @override
  String get trayHintTitle => '應用程式在背景執行中';

  @override
  String get trayHintDescription => '為節省選單列空間，視窗已隱藏。點選選單列圖示可重新開啟。';

  @override
  String get trayHintSettingsHint => '可在設定中修改此行為。';

  @override
  String get trayHintDismiss => '知道了';

  @override
  String get settingsAutoHideDock => '關閉視窗時自動隱藏 Dock 圖示';

  @override
  String get settingsAutoHideDockHint =>
      '隱藏 Dock 圖示後，僅能透過選單列圖示存取應用程式。如果選單列圖示不可見，請在系統設定中手動開啟。';

  @override
  String get homeHeroLead => '放下鍵盤，只需';

  @override
  String get homeTryIt => '在這裡試試';

  @override
  String get homeTryItHint => '按住按鈕說話，放開後文字會插入到游標所在位置。';

  @override
  String get statTimeSaved => '節省時間';

  @override
  String get statWordCount => '字數統計';

  @override
  String get statSessions => '聽寫次數';

  @override
  String get statUnitMin => '分鐘';

  @override
  String get statUnitWords => '字';

  @override
  String get copy => '複製';

  @override
  String get copied => '已複製';

  @override
  String get settingsGeneral => '一般';

  @override
  String get settingsSubtitle => '介面、聽寫行為、系統權限與語音帳戶。';

  @override
  String get shortcutsSubtitle => '點擊快捷鍵可重新錄製，每個功能最多三個。';

  @override
  String get shortcutsGroupVoice => '語音輸入';

  @override
  String get shortcutsGroupClipboard => '剪貼簿';

  @override
  String get shortcutsGroupTranslation => '翻譯';

  @override
  String get languagesSubtitle => '你說哪些語言，以及輸出文字的拼寫方式。';

  @override
  String get logsSubtitle => '最近的診斷記錄，最新的在最上面。';

  @override
  String get recordHint => '同時按下按鍵，然後放開';
}
