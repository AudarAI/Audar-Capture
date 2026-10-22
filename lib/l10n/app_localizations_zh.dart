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
  String get audioCodec => '音频编码';

  @override
  String get connectionSection => '连接（开发者）';

  @override
  String get voiceServer => '语音服务器（wss://…）';

  @override
  String get sessionCookie => 'session_id Cookie';

  @override
  String get sessionCookieHelp => '以明文保存在本地，不会写入日志。';

  @override
  String connectionState(String state) {
    return '连接状态：$state';
  }

  @override
  String get connIdle => '空闲';

  @override
  String get connConnecting => '连接中';

  @override
  String get connReady => '已连接';

  @override
  String get connBackoff => '重连中';

  @override
  String get connClosed => '已关闭';

  @override
  String get audarSection => 'Audar 语音服务';

  @override
  String get sttBackend => '语音后端';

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
  String get audioCodec => '音訊編碼';

  @override
  String get connectionSection => '連線（開發者）';

  @override
  String get voiceServer => '語音伺服器（wss://…）';

  @override
  String get sessionCookie => 'session_id Cookie';

  @override
  String get sessionCookieHelp => '以明文儲存在本機，不會寫入記錄檔。';

  @override
  String connectionState(String state) {
    return '連線狀態：$state';
  }

  @override
  String get connIdle => '閒置';

  @override
  String get connConnecting => '連線中';

  @override
  String get connReady => '已連線';

  @override
  String get connBackoff => '重新連線中';

  @override
  String get connClosed => '已關閉';

  @override
  String get audarSection => 'Audar 語音服務';

  @override
  String get sttBackend => '語音後端';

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
}
