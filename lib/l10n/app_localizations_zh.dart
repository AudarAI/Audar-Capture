// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => 'Audar Capture';

  @override
  String get navHome => '首页';

  @override
  String get navShortcuts => '快捷键';

  @override
  String get navSettings => '设置';

  @override
  String get askAudarOpened => 'Ask Audar（双击触发）';

  @override
  String get floatBarReady => '就绪';

  @override
  String get floatBarOpening => '正在开启…';

  @override
  String get floatBarListening => '正在聆听';

  @override
  String get floatBarThinking => '思考中…';

  @override
  String floatBarViaCloud(String status) {
    return '$status · Audar 云端';
  }

  @override
  String get floatBarInserted => '已插入';

  @override
  String get floatBarCopied => '已复制，请粘贴到需要的位置';

  @override
  String get floatBarCancelled => '已取消';

  @override
  String get floatBarHoldHint => '说话时请按住';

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
    return '在任意应用中按住 $key 即可听写。';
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
  String get history => '最近记录';

  @override
  String get historyEmpty => '还没有记录。';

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
  String get followSystem => '跟随系统';

  @override
  String get settingsTitle => '设置';

  @override
  String get interfaceLanguage => '界面语言';

  @override
  String get showLiveTranscript => '听写时显示实时转写';

  @override
  String get dictationEnabled => '启用听写';

  @override
  String get agentModeSetting => '双击打开 Ask Audar';

  @override
  String get audarSection => 'Audar 语音服务';

  @override
  String get audarApiBase => 'Audar API 地址（https://…）';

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
  String get loginTitle => 'Audar Capture';

  @override
  String get loginSubtitle => '声音，不止于言。';

  @override
  String get loginBrowserDesc => '用声音表达自我、记录灵感、完成工作。';

  @override
  String get loginWithBrowser => '使用 AudarAI 继续';

  @override
  String get loginSigningIn => '正在等待浏览器…';

  @override
  String get loginReopen => '重新打开授权页';

  @override
  String get loginFooter => 'AudarAI 出品';

  @override
  String get loginServer => '服务器';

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
    return '由 $app 启动（例如 flutter run）：macOS 检查的是 $app 的权限，而不是 Audar Capture 的。请给 $app 授权，或在 Finder 中打开构建出的 Audar Capture.app，再用 flutter attach 连接。';
  }

  @override
  String get permDiagAdHoc =>
      '使用临时（ad-hoc）签名：每次重新构建签名都会变化，之前的授权会失效。请在列表中移除 Audar Capture（−）后重新添加，或改用开发者团队签名。';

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
  String get trayQuit => '退出 Audar Capture';

  @override
  String get trayTooltip => 'Audar Capture';

  @override
  String get homeHotkeyInactive =>
      '全局快捷键尚未生效：请在“系统设置 › 隐私与安全性 › 辅助功能”中允许 Audar Capture。';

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
  String get homeHeadline => '用声音，做更多。';

  @override
  String get homeSubtitle => '像说话一样自然地写作、翻译和记录想法。';

  @override
  String homeDictateWithKey(String key) {
    return '按住 $key 开始听写';
  }

  @override
  String get homeNoShortcut => '尚未设置听写快捷键。';

  @override
  String get homeSetShortcut => '设置快捷键';

  @override
  String get homeShortcutInactiveTitle => '快捷键未生效';

  @override
  String get homeNewMeeting => '新建会议';

  @override
  String get homeImportFile => '导入文件';

  @override
  String get homeInputDefault => '系统默认麦克风';

  @override
  String get homeEngineCloud => '通过 Audar 云端听写';

  @override
  String get homeEngineLocal => '在这台 Mac 上听写';

  @override
  String get homeEngineFallback => '通过 Audar 云端听写（模型未就绪）';

  @override
  String get homeRecentDictations => '最近的听写';

  @override
  String get homeEmptyTitle => '还没有听写记录';

  @override
  String get homeEmptyHint => '试着做一次简短的练习听写，看看效果。';

  @override
  String get homePractice => '练习听写';

  @override
  String get homeFailureTitle => '听写失败';

  @override
  String get homeRetry => '重试';

  @override
  String get homeCopyLast => '复制上一段文字';

  @override
  String get homeDismiss => '关闭';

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
  String get logsSubtitle => '最近的诊断记录，最新的在最上面。';

  @override
  String get recordHint => '同时按下按键，然后松开';

  @override
  String get navMeetingNotes => '会议笔记';

  @override
  String get mnSubtitle => '录制、转录并总结您的音频';

  @override
  String get mnNewNote => '新笔记';

  @override
  String get mnNewNoteDesc => '录制您的会议';

  @override
  String get mnImport => '导入文件';

  @override
  String get mnImportDesc => '音频或视频文件';

  @override
  String get mnImportCloudTitle => '将此文件上传到 Audar 云端？';

  @override
  String mnImportCloudMessage(String name) {
    return '“$name”将被上传以进行转写。即使选择了“在这台 Mac 上”，导入的文件也始终使用 Audar 云端。';
  }

  @override
  String get mnImportCloudConfirm => '上传';

  @override
  String get mnNotes => '笔记';

  @override
  String get mnSearchPlaceholder => '搜索笔记...';

  @override
  String get mnNoMatchingNotes => '没有匹配的笔记';

  @override
  String get mnNoNotesYet => '暂无笔记';

  @override
  String get mnUploadFailed => '上传失败';

  @override
  String get mnEmptyRecording => '空录音';

  @override
  String mnApproxDuration(int minutes) {
    return '约 $minutes 分钟';
  }

  @override
  String get mnUnfinished => '未完成的录音';

  @override
  String get mnRetry => '重试';

  @override
  String get mnCloudFetchFailed => '无法连接服务器，仅显示本地项目，我们会持续重试。';

  @override
  String mnCloudFetchRefused(String reason) {
    return '无法加载笔记：$reason';
  }

  @override
  String get mnRecordingStatus => '录音中...';

  @override
  String get mnUploadingStatus => '上传中...';

  @override
  String get mnGeneratingNotes => '正在生成笔记...';

  @override
  String get mnProcessingFailed => '处理失败';

  @override
  String get mnDelete => '删除';

  @override
  String get mnDeleteConfirmTitle => '删除确认';

  @override
  String get mnDeleteConfirmMessage => '确定要删除这条笔记吗？此操作无法撤销。';

  @override
  String get mnDiscardRecordingMessage => '确定要从本机删除这段录音吗？此操作无法撤销。';

  @override
  String get mnRetryError => '上传失败，录音仍保存在本地，可点击重试。';

  @override
  String get mnSignInRequired => '登录 Audar 后即可录制并总结会议。';

  @override
  String mnToday(String time) {
    return '今天 $time';
  }

  @override
  String mnYesterday(String time) {
    return '昨天 $time';
  }

  @override
  String get mnLoadMore => '加载更多';

  @override
  String get mnFinishing => '正在处理您的录音...';

  @override
  String get mnFinishingSubtitle => '通常需要 3-5 分钟。\n您可以随时在会议笔记中查看。';

  @override
  String get mnTranscribing => '转写中…';

  @override
  String get mnListening => '正在聆听…';

  @override
  String get mnNotesPlaceholder => '在此随意记录笔记';

  @override
  String get mnPause => '暂停';

  @override
  String get mnResume => '继续';

  @override
  String get mnEnd => '结束';

  @override
  String get mnTranscript => '转录';

  @override
  String get mnTranscriptEmpty => '转录内容将显示在这里...';

  @override
  String get mnBackToLive => '回到最新';

  @override
  String get mnLiveNetwork => '网络中断。音频仍在本地持续录制，会议纪要不会丢失。网络恢复后，当前转录会自动继续。';

  @override
  String get mnLiveCredits => '余额不足 —— 转录已停止。会议音频已在本地保存，结束时会统一上传。';

  @override
  String get mnLiveAuth => '认证失败 —— 转录已停止。会议音频已在本地保存，结束时会统一上传。';

  @override
  String get mnLiveGeneric => '转录因错误中断 —— 我们会在后台继续尝试。会议音频已在本地保存，不会丢失。';

  @override
  String get mnHardStopTitle => '录制即将自动停止';

  @override
  String get mnHardStopSubtitle => '长时间无活动，笔记将会保存。';

  @override
  String get mnStopNow => '立即停止';

  @override
  String get mnKeepRecording => '继续录制';

  @override
  String mnAutoStopIn(int seconds) {
    return '$seconds 秒后停止';
  }

  @override
  String get mnFailMicrophone => '音频采集失败，请检查麦克风和音频设置。';

  @override
  String get mnFailNoAudio => '没有录到任何声音。';

  @override
  String get mnFailTooLarge => '录音过大，无法上传。';

  @override
  String get mnFailUpload => '上传失败，录音仍保存在本地，可点击重试。';

  @override
  String get mnFailNetwork => '无法连接服务器，录音仍保存在本地，可点击重试。';

  @override
  String get mnFailAuth => '认证失败。请重新登录 Audar 后重试，录音仍保存在本地。';

  @override
  String get mnFailQuota => '余额不足。录音仍保存在本地，可稍后上传。';

  @override
  String get mnBackToList => '返回列表';

  @override
  String mnImportUploading(int percent) {
    return '上传中... $percent%';
  }

  @override
  String get mnImportCreating => '创建笔记中...';

  @override
  String get mnImportTooLarge => '最大文件大小：1 GB';

  @override
  String get mnDismiss => '关闭';

  @override
  String get mnNotesTab => '笔记';

  @override
  String get mnTranscriptTab => '转录';

  @override
  String get mnSaving => '保存中...';

  @override
  String get mnSaved => '已保存';

  @override
  String get mnSaveFailed => '保存失败';

  @override
  String get mnUntitled => '无标题';

  @override
  String get mnFailedToLoad => '加载笔记失败';

  @override
  String get mnSummaryPlaceholder => '暂无摘要...';

  @override
  String get mnSummarizing => '总结中...';

  @override
  String get mnSummarizingSubtitle => '通常需要约 30 秒。\n您的笔记很快就会出现在这里。';

  @override
  String get mnTranscriptGenerating => '转录正在生成中...';

  @override
  String get mnNoTranscript => '暂无转录内容';

  @override
  String get mnTranscriptOnlyHint => '转写已保存。生成笔记，提炼要点、行动项与决策。';

  @override
  String get mnGenerateNotes => '生成 AI 笔记';

  @override
  String get mnNotesWillBeIn => 'AI 笔记语言：';

  @override
  String get mnGenerating => '生成中…';

  @override
  String get mnApproxSeconds => '约 30 秒';

  @override
  String get mnRegenerateNotes => '重新生成笔记';

  @override
  String get mnRegenerateFailed => '重新生成失败，原笔记未变更。';

  @override
  String get mnEditNotes => '编辑';

  @override
  String get mnDoneEditing => '完成';

  @override
  String get mnMyNotes => '我的笔记';

  @override
  String mnSpeaker(int n) {
    return '发言人 $n';
  }

  @override
  String get mnMore => '更多';

  @override
  String get mnSpeakerEditTitle => '编辑发言人姓名';

  @override
  String get mnSpeakerUpdated => '发言人姓名更新成功';

  @override
  String get mnSpeakerUpdateFailed => '重命名说话人失败';

  @override
  String get mnSpeakerNameRequired => '发言人姓名为必填项';

  @override
  String get mnEditSpeaker => '编辑发言人姓名';

  @override
  String get mnExport => '导出';

  @override
  String get mnExportNotesRowSubtitle => '将笔记导出为 TXT 或 Markdown';

  @override
  String get mnExportTranscriptRowSubtitle => '将转录导出为 TXT 或 SRT';

  @override
  String get mnExportNotesDescription => '选择笔记的导出格式。';

  @override
  String get mnExportTranscriptDescription => '选择转录的导出格式。';

  @override
  String get mnTxtFormatDesc => '纯文本 (.txt)';

  @override
  String get mnMarkdownFormatDesc => 'Markdown 文档 (.md)';

  @override
  String get mnSrtFormatDesc => '带时间码的字幕文件 (.srt)';

  @override
  String get mnInclude => '包含';

  @override
  String get mnTimestamps => '时间戳';

  @override
  String get mnSrtHint => 'SRT 格式始终包含时间码';

  @override
  String get mnExportNoTranscript => '此录音没有可导出的转录内容。';

  @override
  String get mnExportDialogTitle => '保存会议纪要为';

  @override
  String get mnExportNotesSuccess => '会议纪要已导出';

  @override
  String get mnExportSuccess => '导出成功';

  @override
  String get mnExportEmpty => '笔记为空，无内容可导出';

  @override
  String get mnExportServerError => '导出失败，请稍后重试';

  @override
  String get mnExportSaveError => '无法保存文件';

  @override
  String get mnShowInFolder => '显示';

  @override
  String get mnSettingsNotesLanguage => '笔记语言';

  @override
  String get mnSettingsNotesLanguageHint => 'AI 会议笔记使用的语言。';

  @override
  String get mnNotesLanguageAuto => '与会议相同';

  @override
  String get mnSettingsAutoEnd => '会议自动结束检测';

  @override
  String get mnSettingsAutoEndHint => '当会议似乎已结束时，提醒你停止录制。';

  @override
  String get mnDetectTitle => '检测到会议';

  @override
  String get mnDetectStart => '开始录制';

  @override
  String get mnDetectOpen => '并打开 Audar Capture';

  @override
  String get mnSnoozeTitle => '会议结束提醒静音';

  @override
  String mnSnoozeMinutes(int minutes) {
    return '$minutes 分钟';
  }

  @override
  String get mnSnoozeHour => '1 小时';

  @override
  String get mnSnoozeDay => '1 天';

  @override
  String get navLiveTranslation => '实时翻译';

  @override
  String get ltSubtitle => '实时语音转写与翻译，边说边译。';

  @override
  String get ltModeHeading => '模式';

  @override
  String get ltTranscriptTitle => '文稿';

  @override
  String get ltTranscriptDesc => '在 Audar Capture 内阅读。适合面对面会议。';

  @override
  String get ltSubtitleTitle => '字幕';

  @override
  String get ltSubtitleDesc => '悬浮于任意应用上方，适合 Zoom 或视频。';

  @override
  String get ltSubtitleUnsupported => '悬浮字幕仅支持 macOS。';

  @override
  String get ltSessionHeading => '会话';

  @override
  String get ltSourceLabel => '音频来源';

  @override
  String get ltTranslateTo => '翻译为';

  @override
  String get ltStartSession => '开始会话';

  @override
  String get ltHistory => '历史记录';

  @override
  String get ltHistoryEmpty => '暂无实时翻译记录';

  @override
  String get ltMicrophone => '麦克风';

  @override
  String get ltLanguageOff => '关闭';

  @override
  String get ltAuto => '自动';

  @override
  String get ltLive => '实时';

  @override
  String get ltEmptyHint => '开始说话，翻译将实时显示在这里…';

  @override
  String get ltRecognizingHint => '识别中…';

  @override
  String get ltBackToLive => '回到最新';

  @override
  String get ltTranslating => '翻译中…';

  @override
  String get ltListening => '正在聆听…';

  @override
  String get ltReconnecting => '连接中断，正在重连…';

  @override
  String get ltUnavailableAuth => '认证失败，翻译已停止。请重新登录 Audar。';

  @override
  String get ltUnavailableQuota => '额度不足，翻译已停止。';

  @override
  String get ltFloatingWindow => '收起为字幕';

  @override
  String get ltSettings => '设置';

  @override
  String get ltShowOriginal => '显示原文';

  @override
  String get ltShowOriginalText => '显示原文';

  @override
  String get ltShowTranslation => '显示译文';

  @override
  String get ltShowTranslationText => '显示 AI 翻译内容';

  @override
  String get ltFontSize => '字号';

  @override
  String get ltFontXsmall => '特小';

  @override
  String get ltFontSmall => '小';

  @override
  String get ltFontStandard => '标准';

  @override
  String get ltFontLarge => '大';

  @override
  String get ltFontXlarge => '特大';

  @override
  String get ltEndTitle => '结束本次会话？';

  @override
  String get ltEndSavedHint => '转录将保存到历史记录。';

  @override
  String get ltGenerateNotes => '生成 AI 笔记';

  @override
  String get ltNotesLanguage => '笔记语言';

  @override
  String get ltNotesLanguageTarget => '笔记语言（目标语言）';

  @override
  String get ltEndSession => '结束会话';

  @override
  String get ltEmptyEndMessage => '未识别到任何内容，本次会话不会保存，也不会生成总结。';

  @override
  String get ltEmptySessionToast => '未识别到任何内容，本次会话未保存';

  @override
  String get ltHardStopTitle => '实时翻译即将自动停止';

  @override
  String get ltHardStopSubtitle => '长时间未检测到语音，转写内容将会保存。';

  @override
  String get ltKeepTranslating => '继续翻译';

  @override
  String get ltOpenApp => '打开应用';

  @override
  String get ltNotesUploading => '正在上传录音以生成 AI 笔记…';

  @override
  String get ltNotesInMeetingNotes => '会将本次会话的录音上传到 Audar 云端。笔记会显示在“会议笔记”中。';

  @override
  String get ltOpenNotes => '查看笔记';

  @override
  String get ltDeleteConfirm => '从历史记录中删除此会话？此操作无法撤销。';

  @override
  String get ltDeleteKeepsMeeting => '“会议笔记”中的录音和 AI 笔记会保留，直到你在那里删除它们。';

  @override
  String get ltCopied => '已复制';

  @override
  String get ltBlockedByMeeting => '正在录制会议，请先结束录制再开始实时翻译。';

  @override
  String get mnBlockedByLiveTranslation => '实时翻译正在进行，请先结束再录制会议。';

  @override
  String get ltSignInRequired => '登录 Audar 后即可使用实时翻译。';

  @override
  String get navClipboard => '剪贴板';

  @override
  String get cbSubtitle => '你复制的一切，尽在一处。';

  @override
  String get cbOffTitle => '剪贴板管理器已关闭';

  @override
  String get cbOffHint => '为你复制的所有内容 — 文本、富文本、图片和文件 — 保留可搜索的历史记录，随时粘贴到任何地方。';

  @override
  String get cbTurnOn => '开启';

  @override
  String get cbSearchPlaceholder => '搜索剪贴板历史…';

  @override
  String get cbFilterAll => '全部';

  @override
  String get cbFilterText => '文本';

  @override
  String get cbFilterRich => '富文本';

  @override
  String get cbFilterImage => '图片';

  @override
  String get cbFilterFile => '文件';

  @override
  String get cbFilterPinned => '已固定';

  @override
  String get cbGroupPinned => '已固定';

  @override
  String get cbGroupToday => '今天';

  @override
  String get cbGroupYesterday => '昨天';

  @override
  String get cbGroupEarlier => '更早';

  @override
  String get cbEmptyTitle => '剪贴板还是空的';

  @override
  String get cbEmptyHint => '复制任何文字、图片或文件都会自动记录在这里。';

  @override
  String get cbEmptySearch => '没有匹配的记录';

  @override
  String get cbCopySample => '试试复制这段文字';

  @override
  String get cbSampleText => '来自 Audar Capture 的问候——你的剪贴板历史从这里开始。';

  @override
  String get cbSelectHint => '选择一条记录后在此查看';

  @override
  String get cbViewList => '列表视图';

  @override
  String get cbViewGrid => '网格视图';

  @override
  String get cbCopy => '复制';

  @override
  String get cbCopyPlain => '以纯文本复制';

  @override
  String get cbPaste => '粘贴';

  @override
  String get cbPastePlain => '以纯文本粘贴';

  @override
  String get cbPin => '固定';

  @override
  String get cbUnpin => '取消固定';

  @override
  String get cbDelete => '删除';

  @override
  String get cbCopied => '已复制';

  @override
  String get cbCopyFailed => '复制失败';

  @override
  String get cbPasteFailed => '粘贴失败';

  @override
  String get cbPinFailed => '固定失败';

  @override
  String cbFooterCount(int count) {
    return '$count 条记录';
  }

  @override
  String cbFooterPinned(int count) {
    return '已固定 $count 条';
  }

  @override
  String get cbClearHistory => '清除历史';

  @override
  String get cbClearConfirmTitle => '清除剪贴板历史？';

  @override
  String get cbClearConfirmMessage => '将删除所有未固定的条目，已固定的条目会保留。此操作无法撤销。';

  @override
  String get cbClearAll => '全部清除';

  @override
  String get cbConfirmClear => '再次点击以确认';

  @override
  String get cbJustNow => '刚刚';

  @override
  String cbMinutesAgo(int count) {
    return '$count 分钟前';
  }

  @override
  String cbHoursAgo(int count) {
    return '$count 小时前';
  }

  @override
  String cbDaysAgo(int count) {
    return '$count 天前';
  }

  @override
  String cbMonthsAgo(int count) {
    return '$count 个月前';
  }

  @override
  String get cbNoClips => '暂无记录';

  @override
  String cbOpenHint(String hotkey) {
    return '复制一些内容，然后按 $hotkey 打开此面板';
  }

  @override
  String cbClipCount(int count) {
    return '$count 条记录';
  }

  @override
  String cbPinnedCount(int count) {
    return '· 已固定 $count 条';
  }

  @override
  String get cbOpenApp => '打开 Audar Capture 剪贴板';

  @override
  String get cbOpenPanel => '打开面板';

  @override
  String get cbPanelShortcut => '打开剪贴板面板';

  @override
  String get cbPanelShortcutHint => '随时随地唤出剪贴板历史，按回车或 1–9 粘贴。';

  @override
  String get cbPanelShortcutOff => '未设置';

  @override
  String get cbCaptureSelectScroll => '拖动选择要滚动截图的区域 · Esc 取消';

  @override
  String get cbCaptureScrollHint => '滚动该区域，完成后点击「完成」';

  @override
  String get cbCaptureSelectRecording => '拖动选择录制区域，单击录制整个屏幕 · Esc 取消';

  @override
  String get cbCaptureDone => '完成';

  @override
  String get cbCaptureCancel => '取消';

  @override
  String get cbCaptureStop => '停止';

  @override
  String get cbOpenFile => '打开';

  @override
  String get cbRevealFile => '在访达中显示';

  @override
  String get cbOpenFailed => '无法打开文件，可能已被移动或删除';

  @override
  String get cbSettings => '设置';

  @override
  String get cbEnabled => '剪贴板管理器';

  @override
  String get cbMaxClips => '历史记录上限';

  @override
  String get cbMaxClipsHint => '保留的记录条数（10–10,000）。最旧的未固定记录会被优先移除。';

  @override
  String get cbMaxClipsConfirmTitle => '减小历史记录上限？';

  @override
  String cbMaxClipsConfirmMessage(int count) {
    return '将上限降至 $count 后，超出新上限的最旧未固定记录会被立即删除。此操作无法撤销。';
  }

  @override
  String get cbIgnoredApps => '忽略的应用';

  @override
  String get cbIgnoredAppsHint => '来自这些应用的复制内容不会被记录（用逗号分隔，不区分大小写）';

  @override
  String get cbShowOnCopy => '复制时显示面板';

  @override
  String get cbShowOnCopyHint => '每次复制新内容时短暂打开面板';

  @override
  String get cbClearAllData => '清除所有数据';

  @override
  String get cbClearAllDataConfirmTitle => '清除所有剪贴板数据？';

  @override
  String get cbClearAllDataConfirmMessage => '这将删除全部剪贴板历史，包括已固定的记录。此操作无法撤销。';

  @override
  String get cbClearAllDataDone => '已清除所有剪贴板数据';

  @override
  String get cbTextOnly => '在此系统上仅记录文本。';

  @override
  String get cbKbdSelect => '选择';

  @override
  String get cbKbdCopy => '复制';

  @override
  String get cbKbdDelete => '删除';

  @override
  String get cbKbdSearch => '搜索';

  @override
  String cbFiles(int count) {
    return '$count 个文件';
  }

  @override
  String get cbReduce => '减小';

  @override
  String get cbDone => '完成';

  @override
  String get themeLight => '浅色';

  @override
  String get themeDark => '深色';

  @override
  String get themeSystem => '跟随系统';

  @override
  String appearanceTooltip(String mode) {
    return '外观：$mode';
  }

  @override
  String get sidebarHide => '隐藏侧边栏';

  @override
  String get sidebarShow => '显示侧边栏';

  @override
  String get accountMenu => '账户';

  @override
  String get setupTitle => '完成设置';

  @override
  String get seTitle => '语音引擎';

  @override
  String get seSubtitle => '选择将听写和会议转换为文字的位置。';

  @override
  String get seCloud => 'Audar 云端';

  @override
  String get seCloudHint => '适用于任何 Mac，无需安装。音频会发送到 Audar 进行转写。';

  @override
  String get seLocal => '在这台 Mac 上';

  @override
  String get seLocalHint =>
      'Audar-ASR-V2-Edge 在你的 Mac 上运行。除非你开启 Audar 云端备用，音频不会离开设备；登录后，听写和会议转写离线也能使用。';

  @override
  String get sePrivate => '私密';

  @override
  String get seLocalUnsupported => '需要搭载 Apple 芯片且运行 macOS 14 或更高版本的 Mac。';

  @override
  String get seLocalScope =>
      '用于在 Audar 中录制的听写和会议。导入的文件、AI 纪要和实时翻译仍使用 Audar 云端。';

  @override
  String edgeModelMeta(String size) {
    return '阿拉伯语和英语 · $size · AudarAI 出品';
  }

  @override
  String get edgeStatusNotInstalled => '未安装';

  @override
  String get edgeStatusDownloading => '正在下载';

  @override
  String get edgeStatusPaused => '已暂停';

  @override
  String get edgeStatusSettingUp => '正在设置';

  @override
  String get edgeStatusStopped => '未加载';

  @override
  String get edgeStatusStarting => '正在加载';

  @override
  String get edgeStatusReady => '就绪';

  @override
  String get edgeStatusFailed => '需要处理';

  @override
  String get edgeStatusUnsupported => '不可用';

  @override
  String get edgeCheckChip => 'Apple 芯片';

  @override
  String edgeCheckMemory(String size) {
    return '$size 内存';
  }

  @override
  String edgeCheckDisk(String size) {
    return '可用 $size';
  }

  @override
  String edgeNeeds(String size) {
    return '需要约 $size 磁盘空间，加载时占用约 2 GB 内存。';
  }

  @override
  String get edgeLowMemory => '这台 Mac 的内存少于 8 GB，加载模型时其他应用可能会变慢。';

  @override
  String get edgeDownload => '下载模型';

  @override
  String get edgeDetails => '模型详情';

  @override
  String edgeStep(int n) {
    return '第 $n 步，共 3 步';
  }

  @override
  String get edgeStepDownload => '正在下载模型';

  @override
  String get edgeStepSetup => '正在设置语音运行环境';

  @override
  String get edgeStepLoad => '正在加载模型';

  @override
  String edgeProgress(String done, String total) {
    return '$done / $total';
  }

  @override
  String edgeSpeed(String speed) {
    return '$speed/秒';
  }

  @override
  String edgeEtaMinutes(int n) {
    return '约剩 $n 分钟';
  }

  @override
  String get edgeEtaSeconds => '不到一分钟';

  @override
  String get edgeStarting => '正在准备下载…';

  @override
  String get edgeSetupTool => '正在获取安装工具';

  @override
  String get edgeSetupPython => '正在为模型安装 Python';

  @override
  String get edgeSetupPackages => '正在安装 PyTorch、MLX 等组件';

  @override
  String edgeSetupPackage(String name) {
    return '正在下载 $name';
  }

  @override
  String get edgeSetupCheck => '正在检查安装';

  @override
  String get edgeSetupFinish => '即将完成';

  @override
  String get edgeLoadingHint => '首次加载最多需要一分钟。';

  @override
  String get edgePause => '暂停';

  @override
  String get edgeResume => '继续';

  @override
  String get edgeCancel => '取消';

  @override
  String get edgePausedHint => '已暂停。继续后会从中断处接着下载。';

  @override
  String get edgeReadyActive => '就绪。听写和会议将在这台 Mac 上转写。';

  @override
  String get edgeReadyInactive => '已安装。在上方选择“在这台 Mac 上”即可用于听写和会议。';

  @override
  String get edgeStoppedHint => '已安装但未加载。选择“在这台 Mac 上”时会自动加载。';

  @override
  String get edgeLoad => '加载';

  @override
  String get edgeUnload => '卸载内存';

  @override
  String get edgeModeAr => '阿拉伯语';

  @override
  String get edgeModeGulf => '海湾阿拉伯语（口语）';

  @override
  String get edgeQuality => '准确度';

  @override
  String get edgeQualityHint => '“更快”出字更早，但错误可能更多。';

  @override
  String get edgeQualityBest => '最佳';

  @override
  String get edgeQualityFast => '更快';

  @override
  String get edgeFallback => '模型不可用时使用 Audar 云端';

  @override
  String get edgeFallbackHint =>
      '适用于听写和新的会议。关闭时，它们会等待模型或显示错误，而不会把音频发送到 Audar 云端。';

  @override
  String get edgeTry => '用文件试一试';

  @override
  String get edgeTryHint => '转写一段不超过五分钟的 WAV 或 FLAC 录音。';

  @override
  String get edgeTryButton => '选择文件…';

  @override
  String get edgeTryWorking => '正在转写…';

  @override
  String get edgeTryEmpty => '该文件中没有识别到语音。';

  @override
  String get edgeTryFailed => '无法转写该文件。请使用不超过五分钟的 WAV 或 FLAC 录音。';

  @override
  String get edgeTryFileTypes => '音频';

  @override
  String edgeVersion(String v) {
    return '版本 $v';
  }

  @override
  String edgeOnDisk(String size) {
    return '占用磁盘 $size';
  }

  @override
  String edgeMemory(String size) {
    return '内存 $size';
  }

  @override
  String get edgeCheckUpdates => '检查更新';

  @override
  String get edgeChecking => '正在检查…';

  @override
  String get edgeUpToDate => '已是最新';

  @override
  String edgeUpdate(String size) {
    return '更新（$size）';
  }

  @override
  String get edgeUpdateAvailable => '模型有新版本可用。';

  @override
  String get edgeShowInFinder => '在访达中显示';

  @override
  String get edgeRemove => '移除…';

  @override
  String get edgeRemoveTitle => '移除本地模型？';

  @override
  String edgeRemoveMessage(String size) {
    return '这会从这台 Mac 删除模型、运行环境和说话人标注，释放 $size。听写和会议将改用 Audar 云端。';
  }

  @override
  String get edgeRemoveConfirm => '移除';

  @override
  String get edgeInstallTitle => '下载本地模型？';

  @override
  String edgeInstallMessage(String model, String runtime) {
    return '将从 Hugging Face 下载 Audar-ASR-V2-Edge（$model），并从 GitHub 和 Python 软件包索引（PyPI）下载其所需的运行环境（约 $runtime），二者都安装到你的 Audar 文件夹。不会更改 Mac 上的其他内容，可随时移除。';
  }

  @override
  String get edgeInstallTime => '在一般网络下需要 10 到 20 分钟，期间可以继续使用 Audar Capture。';

  @override
  String get edgeLicenseAgree => '我同意 AudarAI 社区许可协议。';

  @override
  String get edgeLicenseRead => '阅读许可协议';

  @override
  String get edgeInstallConfirm => '下载';

  @override
  String get edgeErrNetworkTitle => '下载已中断';

  @override
  String get edgeErrNetwork => '无法连接下载服务器。请检查网络连接；下载会从中断处继续。';

  @override
  String get edgeErrUnavailableTitle => '模型暂时不可用';

  @override
  String get edgeErrUnavailable => 'Hugging Face 目前未提供该模型下载。请稍后再试。';

  @override
  String get edgeErrIntegrityTitle => '有文件已损坏';

  @override
  String get edgeErrIntegrity => '一个下载的文件与校验值不符，已被删除。请重试以重新下载。';

  @override
  String get edgeErrDiskTitle => '磁盘空间不足';

  @override
  String get edgeErrDisk => '请在这台 Mac 上释放一些空间后重试。';

  @override
  String get edgeErrRuntimeTitle => '无法设置语音运行环境';

  @override
  String get edgeErrRuntime => '安装运行环境失败。请重试，或查看安装日志。';

  @override
  String get edgeErrServerTitle => '模型未能加载';

  @override
  String get edgeErrServer => '模型在加载时停止了。请重试，或查看日志。';

  @override
  String get edgeErrUnknownTitle => '出了点问题';

  @override
  String get edgeErrUnknown => '请重试。如果仍然出现，请查看日志。';

  @override
  String get edgeRetry => '重试';

  @override
  String get edgeViewLog => '查看日志';

  @override
  String get mnSpeakerYou => '你';

  @override
  String get mnSpeakerOthers => '其他人';

  @override
  String get mnOnThisMac => '在这台 Mac 上';

  @override
  String get mnCloudFallback =>
      '设备端模型尚未就绪，因此本次会议使用 Audar 云端。音频会发送给 Audar 进行转写。';

  @override
  String get mnSpeakersLoading => '正在准备说话人标注，稍后每行都会显示说话人。';

  @override
  String get mnSpeakersFallback => '本次会议无法使用说话人标注，每行只显示“你”或“其他人”。';

  @override
  String get mnSpeakersNotInstalled =>
      '每行只显示“你”或“其他人”。如需区分每位说话人，请在“设置 › 语音引擎”中添加说话人标注。';

  @override
  String get mnSystemAudioNotAllowed =>
      '目前只录制你的麦克风。允许“系统音频录制”后，通话中其他人的声音也会被录下。';

  @override
  String get mnSystemAudioFailed => '系统音频已停止，现在只录制你的麦克风。';

  @override
  String get mnSystemAudioUnsupported =>
      '目前只录制你的麦克风。录下通话中其他人的声音需要 macOS 14.4 或更高版本。';

  @override
  String get mnOpenSettings => '打开设置';

  @override
  String get mnFinishingOnDevice => '正在这台 Mac 上完成最后几句的转写。';

  @override
  String get mnOnDeviceNoNotes =>
      '这场会议是在这台 Mac 上转写的，因此只有转写稿，没有 AI 纪要。AI 纪要由 Audar 云端生成。';

  @override
  String mnPolishing(int done, int total) {
    return '正在提升准确度：$done/$total 行';
  }

  @override
  String get mnInterrupted => '录制过程中应用已关闭，此前的内容均已保存。';

  @override
  String get mnRecordSystemAudio => '录制通话中其他人的声音';

  @override
  String get mnRecordSystemAudioDesc =>
      '将 Mac 播放的声音（例如 Zoom 或 Meet 通话）一并录入会议录音。需要“系统音频录制”权限。';

  @override
  String get spkTitle => '说话人标注';

  @override
  String spkDesc(String model) {
    return '使用 $model 在这台 Mac 上转写的会议中区分不同的说话人。它同样在这台 Mac 上运行，且只在录制本机会议时运行。';
  }

  @override
  String get spkNeedsEdge => '请先安装本机模型。';

  @override
  String spkSize(String download, String disk) {
    return '下载约 $download，占用磁盘约 $disk。';
  }

  @override
  String get spkInstall => '添加说话人标注';

  @override
  String get spkStageDownload => '正在下载说话人模型';

  @override
  String get spkStagePackages => '正在安装所需组件';

  @override
  String get spkStageConvert => '正在准备模型';

  @override
  String get spkStageCheck => '正在检查能否运行（首次启动约需一分钟）';

  @override
  String get spkReady => '就绪。在这台 Mac 上录制的会议会显示说话人。';

  @override
  String get spkRunning => '正在为当前会议标注说话人。';

  @override
  String get spkStarting => '正在启动…';

  @override
  String get spkFailedInstall => '无法添加说话人标注。';

  @override
  String get spkFailedStart => '说话人标注无法启动。恢复之前，会议只显示“你”或“其他人”。';

  @override
  String get spkRemove => '移除';

  @override
  String get spkRemoveTitle => '移除说话人标注？';

  @override
  String spkRemoveMessage(String size) {
    return '这会从这台 Mac 删除说话人模型及其组件，释放 $size。本机会议将只显示“你”或“其他人”。';
  }

  @override
  String mnSpeakerYouNamed(String name) {
    return '$name（你）';
  }

  @override
  String mnSpeakerCount(int n) {
    return '$n 位说话人';
  }

  @override
  String get mnSearchTranscript => '搜索转写稿';

  @override
  String get mnRenameSpeakers => '重命名说话人';

  @override
  String get mnPlay => '播放';

  @override
  String get mnLive => '实时';

  @override
  String get frTitle => '设置听写';

  @override
  String frStepOf(int step, int total) {
    return '第 $step 步，共 $total 步';
  }

  @override
  String get frSkip => '跳过设置';

  @override
  String get frBack => '上一步';

  @override
  String get frNextMicrophone => '检查麦克风';

  @override
  String get frNextPractice => '试用快捷键';

  @override
  String get frDone => '完成';

  @override
  String get frPermissionsTitle => '允许听写所需的权限';

  @override
  String get frPermissionsBody => '听写需要以下两项权限，现在不会请求其他权限。';

  @override
  String get frProcessingCloud => '在 Audar 云端处理';

  @override
  String get frProcessingCloudHint => '你说的内容会发送到 Audar 云端进行转写。你可以在设置中改为在本机处理。';

  @override
  String get frProcessingLocal => '在这台 Mac 上处理';

  @override
  String get frProcessingLocalHint => '你说的内容在这台 Mac 上转写，不会离开本机。';

  @override
  String get frMicNeeded => '让 Audar 在你按住快捷键时听到你的声音。';

  @override
  String get frAccessibilityNeeded => '让 Audar 在任何应用中识别快捷键，并把结果输入到光标所在位置。';

  @override
  String get frAllow => '允许';

  @override
  String get frMicDeniedHelp =>
      '麦克风权限已关闭。请在“系统设置 › 隐私与安全性 › 麦克风”中打开 Audar Capture，然后返回。返回后本页会自动重新检查。';

  @override
  String get frCheckAgain => '重新检查';

  @override
  String get frChecking => '正在检查…';

  @override
  String get frMicTitle => '检查你的麦克风';

  @override
  String get frMicBody => '用平常的音量说几句话。检查期间不会录音，也不会发送任何内容。';

  @override
  String get frInputLabel => '输入设备';

  @override
  String get frInputDefault => '自动选择（系统默认）';

  @override
  String get frLoadingInputs => '正在查找输入设备…';

  @override
  String get frLevelLabel => '输入音量';

  @override
  String get frLevelWaiting => '允许麦克风权限后即可测试输入。';

  @override
  String get frLevelListening => '正在聆听…';

  @override
  String get frLevelNoSound => '还没有检测到声音。请大声一点、靠近一些，或换一个输入设备。';

  @override
  String get frLevelDetected => '已检测到声音';

  @override
  String get frLevelUnavailable => '无法打开此输入设备，请换一个试试。';

  @override
  String get frPracticeTitle => '试用快捷键';

  @override
  String frPracticeBody(String key) {
    return '按住 $key，说一句话，然后松开。文字会出现在下方的练习框中，不会输入到其他应用。';
  }

  @override
  String get frPracticeNoKey => '尚未设置听写快捷键。可以按住下方按钮练习，或在“快捷键”中设置。';

  @override
  String get frKeyLabel => '听写快捷键';

  @override
  String get frKeyReady => '就绪';

  @override
  String get frKeyListening => '正在聆听…';

  @override
  String get frKeyThinking => '正在转写…';

  @override
  String get frShortcutInactive => '允许辅助功能后快捷键才会生效。在此之前，可以按住下方按钮练习。';

  @override
  String get frHoldToPractice => '按住练习';

  @override
  String get frSampleLabel => '练习框';

  @override
  String get frSampleHint => '练习文字会显示在这里，你可以编辑。';

  @override
  String get frRetry => '再试一次';

  @override
  String get frDiscard => '清除';

  @override
  String get frChangeShortcut => '更改快捷键';

  @override
  String get helpSection => '帮助';

  @override
  String get frReplay => '重新查看设置引导';

  @override
  String get frReplayHint => '再次进行权限设置、麦克风检查和快捷键练习。';

  @override
  String get mnNotesCloudLabel => '笔记由 Audar 云端生成';

  @override
  String get mnNotesCloudHint =>
      'AI 笔记由 Audar 云端根据这场会议的转写稿生成。无论笔记是否生成成功，转写稿都会保留在屏幕上，并且可以导出。';

  @override
  String get mnNotesGeneratingCloud =>
      'Audar 云端正在根据转写稿生成笔记。在此期间，你可以继续阅读或导出转写稿。';

  @override
  String get mnNotesReady => '笔记已生成';

  @override
  String get mnNotesEmptyTitle => '无法根据此转写稿生成笔记';

  @override
  String get mnNotesEmptyBody => 'Audar 云端已处理完成，但没有返回任何笔记内容。请尝试重新生成，或换一种笔记语言。';

  @override
  String get mnNotesFailedTitle => '笔记生成失败';

  @override
  String mnNotesFailedReason(String reason) {
    return 'Audar 云端返回：$reason';
  }

  @override
  String get mnNotesFailedOffline => '无法连接 Audar 云端。请检查网络连接后重试。';

  @override
  String get mnNotesFailedGeneric => 'Audar 云端这次未能生成笔记。';

  @override
  String get mnNotesTranscriptSafe => '转写稿已保存，仍可导出。';

  @override
  String get mnRegenerateEmptyKept => 'Audar 云端没有返回笔记内容，当前笔记未变更。';

  @override
  String get mnNoteOverview => '概述';

  @override
  String get mnNoteKeyPoints => '要点';

  @override
  String get mnNoteDecisions => '决策';

  @override
  String get mnNoteActionItems => '行动项';

  @override
  String get mnNoteNextSteps => '后续步骤';

  @override
  String get slTitle => '说话语言';

  @override
  String get slHint => '你在听写、会议和实时翻译中说的语言，与界面语言分开设置。';

  @override
  String get slChange => '更改…';

  @override
  String get slAutomatic => '自动识别';

  @override
  String get slAutomaticCloudHint => 'Audar 云端会在你说话时识别语言。';

  @override
  String get slAutomaticEdgeHint => '设备端模型会判断每段录音是阿拉伯语还是英语。';

  @override
  String get slMixedEdgeHint => '同时选择两种语言时，每段录音会被识别为阿拉伯语或英语。阿拉伯语中夹杂的英语词可能无法识别。';

  @override
  String slEngine(String engine) {
    return '显示$engine支持的选项。语音引擎在“设置 › 语音引擎”中选择。';
  }

  @override
  String get slSearch => '搜索语言';

  @override
  String slNoResults(String query) {
    return '没有与“$query”匹配的语言。';
  }

  @override
  String slNoResultsHint(String engine) {
    return '$engine仅支持这里列出的语言。';
  }

  @override
  String get slSelected => '已选择';

  @override
  String get slMain => '主要';

  @override
  String get slAlso => '也会说';

  @override
  String get slAdd => '添加';

  @override
  String get slChoose => '选择';

  @override
  String slRemove(String language) {
    return '移除$language';
  }

  @override
  String slOneAtATime(String engine) {
    return '$engine一次只能使用一种语言。要在多种语言之间切换，请选择“自动识别”。';
  }

  @override
  String slNotCombinable(String engine) {
    return '无法在$engine上组合使用';
  }

  @override
  String get slVariant => '地区变体';

  @override
  String get slKept => '沿用旧版本的设置';

  @override
  String slUnavailable(String engine) {
    return '$engine不支持';
  }

  @override
  String slIssueTitle(String engine) {
    return '说话语言与$engine不匹配';
  }

  @override
  String slIssueUnsupported(String engine, String languages) {
    return '$engine无法使用$languages。在你重新选择之前将自动识别语言，语音引擎保持不变。';
  }

  @override
  String slIssueTooMany(String engine) {
    return '$engine一次只能使用一种说话语言。在你重新选择之前将自动识别语言，语音引擎保持不变。';
  }

  @override
  String slIssueCombination(String engine, String languages) {
    return '$engine无法同时使用$languages。在你重新选择之前将自动识别语言，语音引擎保持不变。';
  }

  @override
  String get slUseAutomatic => '使用自动识别';

  @override
  String get slChooseLanguages => '选择语言';

  @override
  String get slKeepSupported => '移除不支持的语言';

  @override
  String get slLangAr => '阿拉伯语';

  @override
  String get slLangEn => '英语';

  @override
  String get slLangZh => '中文';

  @override
  String get slLangJa => '日语';

  @override
  String get slLangKo => '韩语';

  @override
  String get slLangEs => '西班牙语';

  @override
  String get slLangFr => '法语';

  @override
  String get slLangDe => '德语';

  @override
  String get slLangPt => '葡萄牙语';

  @override
  String get slLangRu => '俄语';
}

/// The translations for Chinese, using the Han script (`zh_Hant`).
class AppLocalizationsZhHant extends AppLocalizationsZh {
  AppLocalizationsZhHant() : super('zh_Hant');

  @override
  String get appTitle => 'Audar Capture';

  @override
  String get navHome => '首頁';

  @override
  String get navShortcuts => '快捷鍵';

  @override
  String get navSettings => '設定';

  @override
  String get askAudarOpened => 'Ask Audar（按兩下觸發）';

  @override
  String get floatBarReady => '就緒';

  @override
  String get floatBarOpening => '正在開啟…';

  @override
  String get floatBarListening => '正在聆聽';

  @override
  String get floatBarThinking => '思考中…';

  @override
  String floatBarViaCloud(String status) {
    return '$status · Audar 雲端';
  }

  @override
  String get floatBarInserted => '已插入';

  @override
  String get floatBarCopied => '已複製，請貼上到需要的位置';

  @override
  String get floatBarCancelled => '已取消';

  @override
  String get floatBarHoldHint => '說話時請按住';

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
    return '在任何應用程式中按住 $key 即可聽寫。';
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
  String get history => '最近紀錄';

  @override
  String get historyEmpty => '還沒有紀錄。';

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
  String get followSystem => '跟隨系統';

  @override
  String get settingsTitle => '設定';

  @override
  String get interfaceLanguage => '介面語言';

  @override
  String get showLiveTranscript => '聽寫時顯示即時轉寫';

  @override
  String get dictationEnabled => '啟用聽寫';

  @override
  String get agentModeSetting => '按兩下開啟 Ask Audar';

  @override
  String get audarSection => 'Audar 語音服務';

  @override
  String get audarApiBase => 'Audar API 位址（https://…）';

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
  String get loginTitle => 'Audar Capture';

  @override
  String get loginSubtitle => '聲音，不止於言。';

  @override
  String get loginBrowserDesc => '用聲音表達自我、記錄靈感、完成工作。';

  @override
  String get loginWithBrowser => '使用 AudarAI 繼續';

  @override
  String get loginSigningIn => '正在等待瀏覽器…';

  @override
  String get loginReopen => '重新開啟授權頁';

  @override
  String get loginFooter => 'AudarAI 出品';

  @override
  String get loginServer => '伺服器';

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
    return '由 $app 啟動（例如 flutter run）：macOS 檢查的是 $app 的權限，而不是 Audar Capture 的。請授權給 $app，或在 Finder 中開啟建置出的 Audar Capture.app，再用 flutter attach 連線。';
  }

  @override
  String get permDiagAdHoc =>
      '使用臨時（ad-hoc）簽章：每次重新建置簽章都會改變，先前的授權會失效。請在列表中移除 Audar Capture（−）後重新加入，或改用開發者團隊簽章。';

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
  String get trayQuit => '結束 Audar Capture';

  @override
  String get trayTooltip => 'Audar Capture';

  @override
  String get homeHotkeyInactive =>
      '全域快速鍵尚未生效：請在「系統設定 › 隱私權與安全性 › 輔助使用」中允許 Audar Capture。';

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
  String get homeHeadline => '用聲音，做更多。';

  @override
  String get homeSubtitle => '像說話一樣自然地寫作、翻譯和記錄想法。';

  @override
  String homeDictateWithKey(String key) {
    return '按住 $key 開始聽寫';
  }

  @override
  String get homeNoShortcut => '尚未設定聽寫快速鍵。';

  @override
  String get homeSetShortcut => '設定快速鍵';

  @override
  String get homeShortcutInactiveTitle => '快速鍵未生效';

  @override
  String get homeNewMeeting => '新增會議';

  @override
  String get homeImportFile => '匯入檔案';

  @override
  String get homeInputDefault => '系統預設麥克風';

  @override
  String get homeEngineCloud => '透過 Audar 雲端聽寫';

  @override
  String get homeEngineLocal => '在這台 Mac 上聽寫';

  @override
  String get homeEngineFallback => '透過 Audar 雲端聽寫（模型尚未就緒）';

  @override
  String get homeRecentDictations => '最近的聽寫';

  @override
  String get homeEmptyTitle => '還沒有聽寫記錄';

  @override
  String get homeEmptyHint => '試著做一次簡短的練習聽寫，看看效果。';

  @override
  String get homePractice => '練習聽寫';

  @override
  String get homeFailureTitle => '聽寫失敗';

  @override
  String get homeRetry => '重試';

  @override
  String get homeCopyLast => '複製上一段文字';

  @override
  String get homeDismiss => '關閉';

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
  String get logsSubtitle => '最近的診斷記錄，最新的在最上面。';

  @override
  String get recordHint => '同時按下按鍵，然後放開';

  @override
  String get navMeetingNotes => '會議筆記';

  @override
  String get mnSubtitle => '錄製、轉錄並總結您的音訊';

  @override
  String get mnNewNote => '新筆記';

  @override
  String get mnNewNoteDesc => '錄製您的會議';

  @override
  String get mnImport => '匯入檔案';

  @override
  String get mnImportDesc => '音訊或影片檔案';

  @override
  String get mnImportCloudTitle => '將此檔案上傳到 Audar 雲端？';

  @override
  String mnImportCloudMessage(String name) {
    return '「$name」將被上傳以進行轉寫。即使選擇了「在這台 Mac 上」，匯入的檔案也一律使用 Audar 雲端。';
  }

  @override
  String get mnImportCloudConfirm => '上傳';

  @override
  String get mnNotes => '筆記';

  @override
  String get mnSearchPlaceholder => '搜尋筆記...';

  @override
  String get mnNoMatchingNotes => '沒有符合的筆記';

  @override
  String get mnNoNotesYet => '尚無筆記';

  @override
  String get mnUploadFailed => '上傳失敗';

  @override
  String get mnEmptyRecording => '空錄音';

  @override
  String mnApproxDuration(int minutes) {
    return '約 $minutes 分鐘';
  }

  @override
  String get mnUnfinished => '未完成的錄音';

  @override
  String get mnRetry => '重試';

  @override
  String get mnCloudFetchFailed => '無法連接伺服器，目前僅顯示本機項目，我們會持續嘗試。';

  @override
  String mnCloudFetchRefused(String reason) {
    return '無法載入筆記：$reason';
  }

  @override
  String get mnRecordingStatus => '錄音中...';

  @override
  String get mnUploadingStatus => '上傳中...';

  @override
  String get mnGeneratingNotes => '正在產生筆記...';

  @override
  String get mnProcessingFailed => '處理失敗';

  @override
  String get mnDelete => '刪除';

  @override
  String get mnDeleteConfirmTitle => '刪除確認';

  @override
  String get mnDeleteConfirmMessage => '確定要刪除這條筆記嗎？此操作無法復原。';

  @override
  String get mnDiscardRecordingMessage => '確定要從本機刪除這段錄音嗎？此操作無法復原。';

  @override
  String get mnRetryError => '上傳失敗，錄音仍保存在本機，可點擊重試。';

  @override
  String get mnSignInRequired => '登入 Audar 後即可錄製並總結會議。';

  @override
  String mnToday(String time) {
    return '今天 $time';
  }

  @override
  String mnYesterday(String time) {
    return '昨天 $time';
  }

  @override
  String get mnLoadMore => '載入更多';

  @override
  String get mnFinishing => '正在處理您的錄音...';

  @override
  String get mnFinishingSubtitle => '通常需要 3-5 分鐘。\n您可以隨時在會議筆記中查看。';

  @override
  String get mnTranscribing => '轉寫中…';

  @override
  String get mnListening => '正在聆聽…';

  @override
  String get mnNotesPlaceholder => '在此隨意記錄筆記';

  @override
  String get mnPause => '暫停';

  @override
  String get mnResume => '繼續';

  @override
  String get mnEnd => '結束';

  @override
  String get mnTranscript => '逐字稿';

  @override
  String get mnTranscriptEmpty => '逐字稿內容將顯示在這裡...';

  @override
  String get mnBackToLive => '回到最新';

  @override
  String get mnLiveNetwork => '網路中斷。音訊仍在本機持續錄製，會議記錄不會遺失。網路恢復後，目前的轉錄會自動繼續。';

  @override
  String get mnLiveCredits => '餘額不足 —— 轉錄已停止。會議音訊已在本機儲存，結束時會統一上傳。';

  @override
  String get mnLiveAuth => '認證失敗 —— 轉錄已停止。會議音訊已在本機儲存，結束時會統一上傳。';

  @override
  String get mnLiveGeneric => '轉錄因錯誤中斷 —— 我們會在背景繼續嘗試。會議音訊已在本機儲存，不會遺失。';

  @override
  String get mnHardStopTitle => '錄製即將自動停止';

  @override
  String get mnHardStopSubtitle => '長時間無活動，筆記將會儲存。';

  @override
  String get mnStopNow => '立即停止';

  @override
  String get mnKeepRecording => '繼續錄製';

  @override
  String mnAutoStopIn(int seconds) {
    return '$seconds 秒後停止';
  }

  @override
  String get mnFailMicrophone => '音訊擷取失敗，請檢查麥克風和音訊設定。';

  @override
  String get mnFailNoAudio => '沒有錄到任何聲音。';

  @override
  String get mnFailTooLarge => '錄音過大，無法上傳。';

  @override
  String get mnFailUpload => '上傳失敗，錄音仍保存在本機，可點擊重試。';

  @override
  String get mnFailNetwork => '無法連接伺服器，錄音仍保存在本機，可點擊重試。';

  @override
  String get mnFailAuth => '認證失敗。請重新登入 Audar 後重試，錄音仍保存在本機。';

  @override
  String get mnFailQuota => '餘額不足。錄音仍保存在本機，可稍後上傳。';

  @override
  String get mnBackToList => '返回列表';

  @override
  String mnImportUploading(int percent) {
    return '上傳中... $percent%';
  }

  @override
  String get mnImportCreating => '建立筆記中...';

  @override
  String get mnImportTooLarge => '最大檔案大小：1 GB';

  @override
  String get mnDismiss => '關閉';

  @override
  String get mnNotesTab => '筆記';

  @override
  String get mnTranscriptTab => '逐字稿';

  @override
  String get mnSaving => '儲存中...';

  @override
  String get mnSaved => '已儲存';

  @override
  String get mnSaveFailed => '儲存失敗';

  @override
  String get mnUntitled => '無標題';

  @override
  String get mnFailedToLoad => '載入筆記失敗';

  @override
  String get mnSummaryPlaceholder => '尚無摘要...';

  @override
  String get mnSummarizing => '摘要中...';

  @override
  String get mnSummarizingSubtitle => '通常需要約 30 秒。\n您的筆記很快就會出現在這裡。';

  @override
  String get mnTranscriptGenerating => '逐字稿正在產生中...';

  @override
  String get mnNoTranscript => '尚無逐字稿';

  @override
  String get mnTranscriptOnlyHint => '逐字稿已儲存。產生筆記，萃取重點、行動項目與決策。';

  @override
  String get mnGenerateNotes => '產生 AI 筆記';

  @override
  String get mnNotesWillBeIn => 'AI 筆記語言：';

  @override
  String get mnGenerating => '產生中…';

  @override
  String get mnApproxSeconds => '約 30 秒';

  @override
  String get mnRegenerateNotes => '重新生成筆記';

  @override
  String get mnRegenerateFailed => '重新生成失敗。原始筆記未變更。';

  @override
  String get mnEditNotes => '編輯';

  @override
  String get mnDoneEditing => '完成';

  @override
  String get mnMyNotes => '我的筆記';

  @override
  String mnSpeaker(int n) {
    return '發言者 $n';
  }

  @override
  String get mnMore => '更多';

  @override
  String get mnSpeakerEditTitle => '編輯發言者名稱';

  @override
  String get mnSpeakerUpdated => '發言者名稱已成功更新';

  @override
  String get mnSpeakerUpdateFailed => '重新命名說話人失敗';

  @override
  String get mnSpeakerNameRequired => '發言者名稱為必填項';

  @override
  String get mnEditSpeaker => '編輯發言者名稱';

  @override
  String get mnExport => '匯出';

  @override
  String get mnExportNotesRowSubtitle => '將筆記匯出為 TXT 或 Markdown';

  @override
  String get mnExportTranscriptRowSubtitle => '將逐字稿匯出為 TXT 或 SRT';

  @override
  String get mnExportNotesDescription => '選擇筆記的匯出格式。';

  @override
  String get mnExportTranscriptDescription => '選擇逐字稿的匯出格式。';

  @override
  String get mnTxtFormatDesc => '純文字 (.txt)';

  @override
  String get mnMarkdownFormatDesc => 'Markdown 文件 (.md)';

  @override
  String get mnSrtFormatDesc => '含時間碼的字幕檔 (.srt)';

  @override
  String get mnInclude => '包含';

  @override
  String get mnTimestamps => '時間戳';

  @override
  String get mnSrtHint => 'SRT 始終包含時間碼';

  @override
  String get mnExportNoTranscript => '此錄音沒有可匯出的逐字稿。';

  @override
  String get mnExportDialogTitle => '將會議記錄另存為';

  @override
  String get mnExportNotesSuccess => '會議記錄已匯出';

  @override
  String get mnExportSuccess => '匯出成功';

  @override
  String get mnExportEmpty => '筆記為空，沒有可匯出的內容';

  @override
  String get mnExportServerError => '匯出失敗，請稍後再試';

  @override
  String get mnExportSaveError => '無法儲存檔案';

  @override
  String get mnShowInFolder => '顯示';

  @override
  String get mnSettingsNotesLanguage => '筆記語言';

  @override
  String get mnSettingsNotesLanguageHint => 'AI 會議筆記使用的語言。';

  @override
  String get mnNotesLanguageAuto => '與會議相同';

  @override
  String get mnSettingsAutoEnd => '會議自動結束偵測';

  @override
  String get mnSettingsAutoEndHint => '當會議似乎已結束時，提醒你停止錄製。';

  @override
  String get mnDetectTitle => '偵測到會議';

  @override
  String get mnDetectStart => '開始錄製';

  @override
  String get mnDetectOpen => '並開啟 Audar Capture';

  @override
  String get mnSnoozeTitle => '會議結束提醒靜音';

  @override
  String mnSnoozeMinutes(int minutes) {
    return '$minutes 分鐘';
  }

  @override
  String get mnSnoozeHour => '1 小時';

  @override
  String get mnSnoozeDay => '1 天';

  @override
  String get navLiveTranslation => '即時翻譯';

  @override
  String get ltSubtitle => '即時語音轉寫與翻譯，邊說邊譯。';

  @override
  String get ltModeHeading => '模式';

  @override
  String get ltTranscriptTitle => '文稿';

  @override
  String get ltTranscriptDesc => '在 Audar Capture 內閱讀。適合面對面會議。';

  @override
  String get ltSubtitleTitle => '字幕';

  @override
  String get ltSubtitleDesc => '懸浮於任意應用上方，適合 Zoom 或影片。';

  @override
  String get ltSubtitleUnsupported => '懸浮字幕僅支援 macOS。';

  @override
  String get ltSessionHeading => '會話';

  @override
  String get ltSourceLabel => '音訊來源';

  @override
  String get ltTranslateTo => '翻譯為';

  @override
  String get ltStartSession => '開始會話';

  @override
  String get ltHistory => '歷史紀錄';

  @override
  String get ltHistoryEmpty => '尚無即時翻譯紀錄';

  @override
  String get ltMicrophone => '麥克風';

  @override
  String get ltLanguageOff => '關閉';

  @override
  String get ltAuto => '自動';

  @override
  String get ltLive => '即時';

  @override
  String get ltEmptyHint => '開始說話，翻譯將即時顯示在這裡…';

  @override
  String get ltRecognizingHint => '辨識中…';

  @override
  String get ltBackToLive => '回到最新';

  @override
  String get ltTranslating => '翻譯中…';

  @override
  String get ltListening => '正在聆聽…';

  @override
  String get ltReconnecting => '連線中斷，正在重新連線…';

  @override
  String get ltUnavailableAuth => '驗證失敗，翻譯已停止。請重新登入 Audar。';

  @override
  String get ltUnavailableQuota => '額度不足，翻譯已停止。';

  @override
  String get ltFloatingWindow => '收合為字幕';

  @override
  String get ltSettings => '設定';

  @override
  String get ltShowOriginal => '顯示原文';

  @override
  String get ltShowOriginalText => '顯示原文';

  @override
  String get ltShowTranslation => '顯示譯文';

  @override
  String get ltShowTranslationText => '顯示 AI 翻譯內容';

  @override
  String get ltFontSize => '文字大小';

  @override
  String get ltFontXsmall => '特小';

  @override
  String get ltFontSmall => '小';

  @override
  String get ltFontStandard => '標準';

  @override
  String get ltFontLarge => '大';

  @override
  String get ltFontXlarge => '特大';

  @override
  String get ltEndTitle => '結束本次會話？';

  @override
  String get ltEndSavedHint => '轉錄將儲存到歷史紀錄。';

  @override
  String get ltGenerateNotes => '產生 AI 筆記';

  @override
  String get ltNotesLanguage => '筆記語言';

  @override
  String get ltNotesLanguageTarget => '筆記語言（目標語言）';

  @override
  String get ltEndSession => '結束會話';

  @override
  String get ltEmptyEndMessage => '未辨識到任何內容，本次工作階段不會儲存，也不會產生總結。';

  @override
  String get ltEmptySessionToast => '未辨識到任何內容，本次工作階段未儲存';

  @override
  String get ltHardStopTitle => '即時翻譯即將自動停止';

  @override
  String get ltHardStopSubtitle => '長時間未偵測到語音，轉寫內容將會儲存。';

  @override
  String get ltKeepTranslating => '繼續翻譯';

  @override
  String get ltOpenApp => '開啟應用程式';

  @override
  String get ltNotesUploading => '正在上傳錄音以產生 AI 筆記…';

  @override
  String get ltNotesInMeetingNotes => '會將本次會話的錄音上傳到 Audar 雲端。筆記會顯示在「會議筆記」中。';

  @override
  String get ltOpenNotes => '查看筆記';

  @override
  String get ltDeleteConfirm => '從歷史紀錄中刪除此會話？此操作無法復原。';

  @override
  String get ltDeleteKeepsMeeting => '「會議筆記」中的錄音和 AI 筆記會保留，直到你在那裡刪除它們。';

  @override
  String get ltCopied => '已複製';

  @override
  String get ltBlockedByMeeting => '正在錄製會議，請先結束錄製再開始即時翻譯。';

  @override
  String get mnBlockedByLiveTranslation => '即時翻譯正在進行，請先結束再錄製會議。';

  @override
  String get ltSignInRequired => '登入 Audar 後即可使用即時翻譯。';

  @override
  String get navClipboard => '剪貼簿';

  @override
  String get cbSubtitle => '你複製的一切，盡在一處。';

  @override
  String get cbOffTitle => '剪貼簿管理器已關閉';

  @override
  String get cbOffHint => '為你複製的所有內容 — 文字、格式化內容、圖片和檔案 — 保留可搜尋的歷史紀錄，隨時貼上到任何地方。';

  @override
  String get cbTurnOn => '開啟';

  @override
  String get cbSearchPlaceholder => '搜尋剪貼簿歷史…';

  @override
  String get cbFilterAll => '全部';

  @override
  String get cbFilterText => '文字';

  @override
  String get cbFilterRich => '格式化';

  @override
  String get cbFilterImage => '圖片';

  @override
  String get cbFilterFile => '檔案';

  @override
  String get cbFilterPinned => '已釘選';

  @override
  String get cbGroupPinned => '已釘選';

  @override
  String get cbGroupToday => '今天';

  @override
  String get cbGroupYesterday => '昨天';

  @override
  String get cbGroupEarlier => '更早';

  @override
  String get cbEmptyTitle => '剪貼簿還是空的';

  @override
  String get cbEmptyHint => '複製任何文字、圖片或檔案都會自動記錄在這裡。';

  @override
  String get cbEmptySearch => '沒有符合的紀錄';

  @override
  String get cbCopySample => '試試複製這段文字';

  @override
  String get cbSampleText => '來自 Audar Capture 的問候——你的剪貼簿歷史從這裡開始。';

  @override
  String get cbSelectHint => '選取一筆紀錄後在此檢視';

  @override
  String get cbViewList => '清單檢視';

  @override
  String get cbViewGrid => '格狀檢視';

  @override
  String get cbCopy => '複製';

  @override
  String get cbCopyPlain => '以純文字複製';

  @override
  String get cbPaste => '貼上';

  @override
  String get cbPastePlain => '以純文字貼上';

  @override
  String get cbPin => '釘選';

  @override
  String get cbUnpin => '取消釘選';

  @override
  String get cbDelete => '刪除';

  @override
  String get cbCopied => '已複製';

  @override
  String get cbCopyFailed => '複製失敗';

  @override
  String get cbPasteFailed => '貼上失敗';

  @override
  String get cbPinFailed => '釘選失敗';

  @override
  String cbFooterCount(int count) {
    return '$count 筆紀錄';
  }

  @override
  String cbFooterPinned(int count) {
    return '已釘選 $count 筆';
  }

  @override
  String get cbClearHistory => '清除歷史';

  @override
  String get cbClearConfirmTitle => '清除剪貼簿歷史？';

  @override
  String get cbClearConfirmMessage => '將刪除所有未固定的項目，已固定的項目會保留。此操作無法復原。';

  @override
  String get cbClearAll => '全部清除';

  @override
  String get cbConfirmClear => '再按一次以確認';

  @override
  String get cbJustNow => '剛剛';

  @override
  String cbMinutesAgo(int count) {
    return '$count 分鐘前';
  }

  @override
  String cbHoursAgo(int count) {
    return '$count 小時前';
  }

  @override
  String cbDaysAgo(int count) {
    return '$count 天前';
  }

  @override
  String cbMonthsAgo(int count) {
    return '$count 個月前';
  }

  @override
  String get cbNoClips => '暫無紀錄';

  @override
  String cbOpenHint(String hotkey) {
    return '複製一些內容，然後按 $hotkey 開啟此面板';
  }

  @override
  String cbClipCount(int count) {
    return '$count 筆紀錄';
  }

  @override
  String cbPinnedCount(int count) {
    return '· 已釘選 $count 筆';
  }

  @override
  String get cbOpenApp => '打開 Audar Capture 剪貼簿';

  @override
  String get cbOpenPanel => '開啟面板';

  @override
  String get cbPanelShortcut => '開啟剪貼簿面板';

  @override
  String get cbPanelShortcutHint => '隨時隨地喚出剪貼簿歷史，按 Return 或 1–9 貼上。';

  @override
  String get cbPanelShortcutOff => '未設定';

  @override
  String get cbCaptureSelectScroll => '拖曳選擇要捲動截圖的區域 · Esc 取消';

  @override
  String get cbCaptureScrollHint => '捲動該區域，完成後點擊「完成」';

  @override
  String get cbCaptureSelectRecording => '拖曳選擇錄製區域，按一下錄製整個螢幕 · Esc 取消';

  @override
  String get cbCaptureDone => '完成';

  @override
  String get cbCaptureCancel => '取消';

  @override
  String get cbCaptureStop => '停止';

  @override
  String get cbOpenFile => '打開';

  @override
  String get cbRevealFile => '在 Finder 中顯示';

  @override
  String get cbOpenFailed => '無法打開檔案，可能已被移動或刪除';

  @override
  String get cbSettings => '設定';

  @override
  String get cbEnabled => '剪貼簿管理器';

  @override
  String get cbMaxClips => '歷史紀錄上限';

  @override
  String get cbMaxClipsHint => '保留的紀錄筆數（10–10,000）。最舊的未釘選紀錄會優先移除。';

  @override
  String get cbMaxClipsConfirmTitle => '縮減歷史紀錄上限？';

  @override
  String cbMaxClipsConfirmMessage(int count) {
    return '將上限降至 $count 後，超出新上限的最舊未釘選紀錄會被立即刪除。此操作無法復原。';
  }

  @override
  String get cbIgnoredApps => '忽略的應用程式';

  @override
  String get cbIgnoredAppsHint => '來自這些應用程式的複製內容不會被記錄（以逗號分隔，不區分大小寫）';

  @override
  String get cbShowOnCopy => '複製時顯示面板';

  @override
  String get cbShowOnCopyHint => '每次複製新內容時短暫開啟面板';

  @override
  String get cbClearAllData => '清除所有資料';

  @override
  String get cbClearAllDataConfirmTitle => '清除所有剪貼簿資料？';

  @override
  String get cbClearAllDataConfirmMessage => '這將刪除全部剪貼簿歷史，包括已釘選的紀錄。此操作無法復原。';

  @override
  String get cbClearAllDataDone => '已清除所有剪貼簿資料';

  @override
  String get cbTextOnly => '在此系統上僅記錄文字。';

  @override
  String get cbKbdSelect => '選擇';

  @override
  String get cbKbdCopy => '複製';

  @override
  String get cbKbdDelete => '刪除';

  @override
  String get cbKbdSearch => '搜尋';

  @override
  String cbFiles(int count) {
    return '$count 個檔案';
  }

  @override
  String get cbReduce => '縮減';

  @override
  String get cbDone => '完成';

  @override
  String get themeLight => '淺色';

  @override
  String get themeDark => '深色';

  @override
  String get themeSystem => '跟隨系統';

  @override
  String appearanceTooltip(String mode) {
    return '外觀：$mode';
  }

  @override
  String get sidebarHide => '隱藏側邊欄';

  @override
  String get sidebarShow => '顯示側邊欄';

  @override
  String get accountMenu => '帳戶';

  @override
  String get setupTitle => '完成設定';

  @override
  String get seTitle => '語音引擎';

  @override
  String get seSubtitle => '選擇將聽寫和會議轉換為文字的位置。';

  @override
  String get seCloud => 'Audar 雲端';

  @override
  String get seCloudHint => '適用于任何 Mac，無需安裝。音頻會發送到 Audar 進行轉寫。';

  @override
  String get seLocal => '在這台 Mac 上';

  @override
  String get seLocalHint =>
      'Audar-ASR-V2-Edge 在你的 Mac 上運行。除非你開啟 Audar 雲端備用，音頻不會離開設備；登入後，聽寫和會議轉寫離線也能使用。';

  @override
  String get sePrivate => '私密';

  @override
  String get seLocalUnsupported => '需要搭載 Apple 晶片且執行 macOS 14 或更新版本的 Mac。';

  @override
  String get seLocalScope =>
      '用於在 Audar 中錄製的聽寫和會議。匯入的檔案、AI 紀要和實時翻譯仍使用 Audar 雲端。';

  @override
  String edgeModelMeta(String size) {
    return '阿拉伯語和英語 · $size · AudarAI 出品';
  }

  @override
  String get edgeStatusNotInstalled => '未安裝';

  @override
  String get edgeStatusDownloading => '正在下載';

  @override
  String get edgeStatusPaused => '已暫停';

  @override
  String get edgeStatusSettingUp => '正在設置';

  @override
  String get edgeStatusStopped => '未加載';

  @override
  String get edgeStatusStarting => '正在加載';

  @override
  String get edgeStatusReady => '就緒';

  @override
  String get edgeStatusFailed => '需要處理';

  @override
  String get edgeStatusUnsupported => '不可用';

  @override
  String get edgeCheckChip => 'Apple 晶片';

  @override
  String edgeCheckMemory(String size) {
    return '$size 記憶體';
  }

  @override
  String edgeCheckDisk(String size) {
    return '可用 $size';
  }

  @override
  String edgeNeeds(String size) {
    return '需要約 $size 磁碟空間，載入時佔用約 2 GB 記憶體。';
  }

  @override
  String get edgeLowMemory => '這台 Mac 的記憶體少於 8 GB，載入模型時其他應用程式可能會變慢。';

  @override
  String get edgeDownload => '下載模型';

  @override
  String get edgeDetails => '模型詳情';

  @override
  String edgeStep(int n) {
    return '第 $n 步，共 3 步';
  }

  @override
  String get edgeStepDownload => '正在下載模型';

  @override
  String get edgeStepSetup => '正在設置語音運行環境';

  @override
  String get edgeStepLoad => '正在加載模型';

  @override
  String edgeProgress(String done, String total) {
    return '$done / $total';
  }

  @override
  String edgeSpeed(String speed) {
    return '$speed/秒';
  }

  @override
  String edgeEtaMinutes(int n) {
    return '約剩 $n 分鐘';
  }

  @override
  String get edgeEtaSeconds => '不到一分鐘';

  @override
  String get edgeStarting => '正在準備下載…';

  @override
  String get edgeSetupTool => '正在獲取安裝工具';

  @override
  String get edgeSetupPython => '正在為模型安裝 Python';

  @override
  String get edgeSetupPackages => '正在安裝 PyTorch、MLX 等組件';

  @override
  String edgeSetupPackage(String name) {
    return '正在下載 $name';
  }

  @override
  String get edgeSetupCheck => '正在檢查安裝';

  @override
  String get edgeSetupFinish => '即將完成';

  @override
  String get edgeLoadingHint => '首次加載最多需要一分鐘。';

  @override
  String get edgePause => '暫停';

  @override
  String get edgeResume => '繼續';

  @override
  String get edgeCancel => '取消';

  @override
  String get edgePausedHint => '已暫停。繼續後會從中斷處接著下載。';

  @override
  String get edgeReadyActive => '就緒。聽寫和會議將在這台 Mac 上轉寫。';

  @override
  String get edgeReadyInactive => '已安裝。在上方選擇「在這台 Mac 上」即可用於聽寫和會議。';

  @override
  String get edgeStoppedHint => '已安裝但未加載。選擇“在這台 Mac 上”時會自動加載。';

  @override
  String get edgeLoad => '加載';

  @override
  String get edgeUnload => '釋放記憶體';

  @override
  String get edgeModeAr => '阿拉伯語';

  @override
  String get edgeModeGulf => '海灣阿拉伯語（口語）';

  @override
  String get edgeQuality => '準確度';

  @override
  String get edgeQualityHint => '“更快”出字更早，但錯誤可能更多。';

  @override
  String get edgeQualityBest => '最佳';

  @override
  String get edgeQualityFast => '更快';

  @override
  String get edgeFallback => '模型不可用時使用 Audar 雲端';

  @override
  String get edgeFallbackHint =>
      '適用於聽寫和新的會議。關閉時，它們會等待模型或顯示錯誤，而不會把音頻傳送到 Audar 雲端。';

  @override
  String get edgeTry => '用文件試一試';

  @override
  String get edgeTryHint => '轉寫一段不超過五分鐘的 WAV 或 FLAC 錄音。';

  @override
  String get edgeTryButton => '選擇文件…';

  @override
  String get edgeTryWorking => '正在轉寫…';

  @override
  String get edgeTryEmpty => '該文件中沒有識別到語音。';

  @override
  String get edgeTryFailed => '無法轉寫該文件。請使用不超過五分鐘的 WAV 或 FLAC 錄音。';

  @override
  String get edgeTryFileTypes => '音頻';

  @override
  String edgeVersion(String v) {
    return '版本 $v';
  }

  @override
  String edgeOnDisk(String size) {
    return '佔用磁碟 $size';
  }

  @override
  String edgeMemory(String size) {
    return '記憶體 $size';
  }

  @override
  String get edgeCheckUpdates => '檢查更新';

  @override
  String get edgeChecking => '正在檢查…';

  @override
  String get edgeUpToDate => '已是最新';

  @override
  String edgeUpdate(String size) {
    return '更新（$size）';
  }

  @override
  String get edgeUpdateAvailable => '模型有新版本可用。';

  @override
  String get edgeShowInFinder => '在 Finder 中顯示';

  @override
  String get edgeRemove => '移除…';

  @override
  String get edgeRemoveTitle => '移除本地模型？';

  @override
  String edgeRemoveMessage(String size) {
    return '這會從這台 Mac 刪除模型、運行環境和說話人標註，釋放 $size。聽寫和會議將改用 Audar 雲端。';
  }

  @override
  String get edgeRemoveConfirm => '移除';

  @override
  String get edgeInstallTitle => '下載本地模型？';

  @override
  String edgeInstallMessage(String model, String runtime) {
    return '將從 Hugging Face 下載 Audar-ASR-V2-Edge（$model），並從 GitHub 和 Python 套件索引（PyPI）下載其所需的運行環境（約 $runtime），兩者都安裝到你的 Audar 文件夾。不會更改 Mac 上的其他內容，可隨時移除。';
  }

  @override
  String get edgeInstallTime => '在一般網絡下需要 10 到 20 分鐘，期間可以繼續使用 Audar Capture。';

  @override
  String get edgeLicenseAgree => '我同意 AudarAI 社區許可協議。';

  @override
  String get edgeLicenseRead => '閱讀許可協議';

  @override
  String get edgeInstallConfirm => '下載';

  @override
  String get edgeErrNetworkTitle => '下載已中斷';

  @override
  String get edgeErrNetwork => '無法連接下載伺服器。請檢查網絡連接；下載會從中斷處繼續。';

  @override
  String get edgeErrUnavailableTitle => '模型暫時不可用';

  @override
  String get edgeErrUnavailable => 'Hugging Face 目前未提供該模型下載。請稍後再試。';

  @override
  String get edgeErrIntegrityTitle => '有文件已損壞';

  @override
  String get edgeErrIntegrity => '一个下載的文件與校驗值不符，已被刪除。請重試以重新下載。';

  @override
  String get edgeErrDiskTitle => '磁碟空間不足';

  @override
  String get edgeErrDisk => '請在這台 Mac 上釋放一些空間後重試。';

  @override
  String get edgeErrRuntimeTitle => '無法設置語音運行環境';

  @override
  String get edgeErrRuntime => '安裝運行環境失敗。請重試，或查看安裝日誌。';

  @override
  String get edgeErrServerTitle => '模型未能加載';

  @override
  String get edgeErrServer => '模型在加載時停止了。請重試，或查看日誌。';

  @override
  String get edgeErrUnknownTitle => '出了點問題';

  @override
  String get edgeErrUnknown => '請重試。如果仍然出現，請查看日誌。';

  @override
  String get edgeRetry => '重試';

  @override
  String get edgeViewLog => '查看日誌';

  @override
  String get mnSpeakerYou => '你';

  @override
  String get mnSpeakerOthers => '其他人';

  @override
  String get mnOnThisMac => '在這台 Mac 上';

  @override
  String get mnCloudFallback =>
      '裝置端模型尚未就緒，因此本次會議使用 Audar 雲端。音訊會傳送給 Audar 進行轉寫。';

  @override
  String get mnSpeakersLoading => '正在準備說話人標註，稍後每行都會顯示說話人。';

  @override
  String get mnSpeakersFallback => '本次會議無法使用說話人標註，每行只顯示「你」或「其他人」。';

  @override
  String get mnSpeakersNotInstalled =>
      '每行只顯示「你」或「其他人」。如需區分每位說話人，請在「設定 › 語音引擎」中加入說話人標註。';

  @override
  String get mnSystemAudioNotAllowed =>
      '目前只錄製你的麥克風。允許「系統音訊錄製」後，通話中其他人的聲音也會被錄下。';

  @override
  String get mnSystemAudioFailed => '系統音訊已停止，現在只錄製你的麥克風。';

  @override
  String get mnSystemAudioUnsupported =>
      '目前只錄製你的麥克風。錄下通話中其他人的聲音需要 macOS 14.4 或更高版本。';

  @override
  String get mnOpenSettings => '打開設定';

  @override
  String get mnFinishingOnDevice => '正在這台 Mac 上完成最後幾句的轉寫。';

  @override
  String get mnOnDeviceNoNotes =>
      '這場會議是在這台 Mac 上轉寫的，因此只有轉寫稿，沒有 AI 紀要。AI 紀要由 Audar 雲端生成。';

  @override
  String mnPolishing(int done, int total) {
    return '正在提升準確度：$done/$total 行';
  }

  @override
  String get mnInterrupted => '錄製過程中應用已關閉，此前的內容均已儲存。';

  @override
  String get mnRecordSystemAudio => '錄製通話中其他人的聲音';

  @override
  String get mnRecordSystemAudioDesc =>
      '將 Mac 播放的聲音（例如 Zoom 或 Meet 通話）一併錄入會議錄音。需要「系統音訊錄製」權限。';

  @override
  String get spkTitle => '說話人標註';

  @override
  String spkDesc(String model) {
    return '使用 $model 在這台 Mac 上轉寫的會議中區分不同的說話人。它同樣在這台 Mac 上運行，且只在錄製本機會議時運行。';
  }

  @override
  String get spkNeedsEdge => '請先安裝本機模型。';

  @override
  String spkSize(String download, String disk) {
    return '下載約 $download，佔用磁碟約 $disk。';
  }

  @override
  String get spkInstall => '加入說話人標註';

  @override
  String get spkStageDownload => '正在下載說話人模型';

  @override
  String get spkStagePackages => '正在安裝所需元件';

  @override
  String get spkStageConvert => '正在準備模型';

  @override
  String get spkStageCheck => '正在檢查能否運行（首次啟動約需一分鐘）';

  @override
  String get spkReady => '就緒。在這台 Mac 上錄製的會議會顯示說話人。';

  @override
  String get spkRunning => '正在為目前會議標註說話人。';

  @override
  String get spkStarting => '正在啟動…';

  @override
  String get spkFailedInstall => '無法加入說話人標註。';

  @override
  String get spkFailedStart => '說話人標註無法啟動。恢復之前，會議只顯示「你」或「其他人」。';

  @override
  String get spkRemove => '移除';

  @override
  String get spkRemoveTitle => '移除說話人標註？';

  @override
  String spkRemoveMessage(String size) {
    return '這會從這台 Mac 刪除說話人模型及其元件，釋放 $size。本機會議將只顯示「你」或「其他人」。';
  }

  @override
  String mnSpeakerYouNamed(String name) {
    return '$name（你）';
  }

  @override
  String mnSpeakerCount(int n) {
    return '$n 位說話人';
  }

  @override
  String get mnSearchTranscript => '搜尋轉寫稿';

  @override
  String get mnRenameSpeakers => '重新命名說話人';

  @override
  String get mnPlay => '播放';

  @override
  String get mnLive => '即時';

  @override
  String get frTitle => '設定聽寫';

  @override
  String frStepOf(int step, int total) {
    return '第 $step 步，共 $total 步';
  }

  @override
  String get frSkip => '略過設定';

  @override
  String get frBack => '上一步';

  @override
  String get frNextMicrophone => '檢查麥克風';

  @override
  String get frNextPractice => '試用快速鍵';

  @override
  String get frDone => '完成';

  @override
  String get frPermissionsTitle => '允許聽寫所需的權限';

  @override
  String get frPermissionsBody => '聽寫需要以下兩項權限，現在不會要求其他權限。';

  @override
  String get frProcessingCloud => '在 Audar 雲端處理';

  @override
  String get frProcessingCloudHint => '你說的內容會傳送到 Audar 雲端進行轉寫。你可以在設定中改為在本機處理。';

  @override
  String get frProcessingLocal => '在這台 Mac 上處理';

  @override
  String get frProcessingLocalHint => '你說的內容在這台 Mac 上轉寫，不會離開本機。';

  @override
  String get frMicNeeded => '讓 Audar 在你按住快速鍵時聽到你的聲音。';

  @override
  String get frAccessibilityNeeded => '讓 Audar 在任何 App 中辨識快速鍵，並把結果輸入到游標所在位置。';

  @override
  String get frAllow => '允許';

  @override
  String get frMicDeniedHelp =>
      '麥克風權限已關閉。請在「系統設定 › 隱私權與安全性 › 麥克風」中開啟 Audar Capture，然後返回。返回後本頁會自動重新檢查。';

  @override
  String get frCheckAgain => '重新檢查';

  @override
  String get frChecking => '正在檢查…';

  @override
  String get frMicTitle => '檢查你的麥克風';

  @override
  String get frMicBody => '用平常的音量說幾句話。檢查期間不會錄音，也不會傳送任何內容。';

  @override
  String get frInputLabel => '輸入裝置';

  @override
  String get frInputDefault => '自動選擇（系統預設）';

  @override
  String get frLoadingInputs => '正在尋找輸入裝置…';

  @override
  String get frLevelLabel => '輸入音量';

  @override
  String get frLevelWaiting => '允許麥克風權限後即可測試輸入。';

  @override
  String get frLevelListening => '正在聆聽…';

  @override
  String get frLevelNoSound => '還沒有偵測到聲音。請大聲一點、靠近一些，或換一個輸入裝置。';

  @override
  String get frLevelDetected => '已偵測到聲音';

  @override
  String get frLevelUnavailable => '無法開啟此輸入裝置，請換一個試試。';

  @override
  String get frPracticeTitle => '試用快速鍵';

  @override
  String frPracticeBody(String key) {
    return '按住 $key，說一句話，然後放開。文字會出現在下方的練習欄位中，不會輸入到其他 App。';
  }

  @override
  String get frPracticeNoKey => '尚未設定聽寫快速鍵。可以按住下方按鈕練習，或在「快速鍵」中設定。';

  @override
  String get frKeyLabel => '聽寫快速鍵';

  @override
  String get frKeyReady => '就緒';

  @override
  String get frKeyListening => '正在聆聽…';

  @override
  String get frKeyThinking => '正在轉寫…';

  @override
  String get frShortcutInactive => '允許輔助使用後快速鍵才會生效。在此之前，可以按住下方按鈕練習。';

  @override
  String get frHoldToPractice => '按住練習';

  @override
  String get frSampleLabel => '練習欄位';

  @override
  String get frSampleHint => '練習文字會顯示在這裡，你可以編輯。';

  @override
  String get frRetry => '再試一次';

  @override
  String get frDiscard => '清除';

  @override
  String get frChangeShortcut => '變更快速鍵';

  @override
  String get helpSection => '說明';

  @override
  String get frReplay => '重新檢視設定引導';

  @override
  String get frReplayHint => '再次進行權限設定、麥克風檢查和快速鍵練習。';

  @override
  String get mnNotesCloudLabel => '筆記由 Audar 雲端產生';

  @override
  String get mnNotesCloudHint =>
      'AI 筆記由 Audar 雲端根據這場會議的轉寫稿產生。無論筆記是否產生成功，轉寫稿都會保留在畫面上，並且可以匯出。';

  @override
  String get mnNotesGeneratingCloud =>
      'Audar 雲端正在根據轉寫稿產生筆記。在此期間，你可以繼續閱讀或匯出轉寫稿。';

  @override
  String get mnNotesReady => '筆記已產生';

  @override
  String get mnNotesEmptyTitle => '無法根據此轉寫稿產生筆記';

  @override
  String get mnNotesEmptyBody => 'Audar 雲端已處理完成，但沒有傳回任何筆記內容。請嘗試重新產生，或換一種筆記語言。';

  @override
  String get mnNotesFailedTitle => '筆記產生失敗';

  @override
  String mnNotesFailedReason(String reason) {
    return 'Audar 雲端回覆：$reason';
  }

  @override
  String get mnNotesFailedOffline => '無法連線至 Audar 雲端。請檢查網路連線後再試一次。';

  @override
  String get mnNotesFailedGeneric => 'Audar 雲端這次未能產生筆記。';

  @override
  String get mnNotesTranscriptSafe => '轉寫稿已儲存，仍可匯出。';

  @override
  String get mnRegenerateEmptyKept => 'Audar 雲端沒有傳回筆記內容，目前筆記未變更。';

  @override
  String get mnNoteOverview => '概述';

  @override
  String get mnNoteKeyPoints => '重點';

  @override
  String get mnNoteDecisions => '決策';

  @override
  String get mnNoteActionItems => '行動項目';

  @override
  String get mnNoteNextSteps => '後續步驟';

  @override
  String get slTitle => '說話語言';

  @override
  String get slHint => '你在聽寫、會議和即時翻譯中說的語言，與介面語言分開設定。';

  @override
  String get slChange => '變更…';

  @override
  String get slAutomatic => '自動辨識';

  @override
  String get slAutomaticCloudHint => 'Audar 雲端會在你說話時辨識語言。';

  @override
  String get slAutomaticEdgeHint => '裝置端模型會判斷每段錄音是阿拉伯語還是英語。';

  @override
  String get slMixedEdgeHint => '同時選擇兩種語言時，每段錄音會被辨識為阿拉伯語或英語。阿拉伯語中夾雜的英語詞可能無法辨識。';

  @override
  String slEngine(String engine) {
    return '顯示$engine支援的選項。語音引擎在「設定 › 語音引擎」中選擇。';
  }

  @override
  String get slSearch => '搜尋語言';

  @override
  String slNoResults(String query) {
    return '沒有符合「$query」的語言。';
  }

  @override
  String slNoResultsHint(String engine) {
    return '$engine僅支援這裡列出的語言。';
  }

  @override
  String get slSelected => '已選擇';

  @override
  String get slMain => '主要';

  @override
  String get slAlso => '也會說';

  @override
  String get slAdd => '新增';

  @override
  String get slChoose => '選擇';

  @override
  String slRemove(String language) {
    return '移除$language';
  }

  @override
  String slOneAtATime(String engine) {
    return '$engine一次只能使用一種語言。要在多種語言之間切換，請選擇「自動辨識」。';
  }

  @override
  String slNotCombinable(String engine) {
    return '無法在$engine上組合使用';
  }

  @override
  String get slVariant => '地區變體';

  @override
  String get slKept => '沿用舊版本的設定';

  @override
  String slUnavailable(String engine) {
    return '$engine不支援';
  }

  @override
  String slIssueTitle(String engine) {
    return '說話語言與$engine不相符';
  }

  @override
  String slIssueUnsupported(String engine, String languages) {
    return '$engine無法使用$languages。在你重新選擇之前將自動辨識語言，語音引擎維持不變。';
  }

  @override
  String slIssueTooMany(String engine) {
    return '$engine一次只能使用一種說話語言。在你重新選擇之前將自動辨識語言，語音引擎維持不變。';
  }

  @override
  String slIssueCombination(String engine, String languages) {
    return '$engine無法同時使用$languages。在你重新選擇之前將自動辨識語言，語音引擎維持不變。';
  }

  @override
  String get slUseAutomatic => '使用自動辨識';

  @override
  String get slChooseLanguages => '選擇語言';

  @override
  String get slKeepSupported => '移除不支援的語言';

  @override
  String get slLangAr => '阿拉伯語';

  @override
  String get slLangEn => '英語';

  @override
  String get slLangZh => '中文';

  @override
  String get slLangJa => '日語';

  @override
  String get slLangKo => '韓語';

  @override
  String get slLangEs => '西班牙語';

  @override
  String get slLangFr => '法語';

  @override
  String get slLangDe => '德語';

  @override
  String get slLangPt => '葡萄牙語';

  @override
  String get slLangRu => '俄語';
}
