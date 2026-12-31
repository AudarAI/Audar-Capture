<p align="center"><a href="README.md">English</a> &nbsp; · &nbsp; <strong>العربية</strong> &nbsp; · &nbsp; <a href="README.zh-CN.md">简体中文</a></p>

<img src="docs/assets/voice.svg" width="100%" alt="Audar Capture — Voice Beyond Words.">

<div dir="rtl">

<p align="center"><strong>أملِ رسائلك، ودوّن اجتماعاتك، وتابع الترجمة الفورية على جهاز ماك.</strong><br>العربية أولًا، ولغات العالم في صميم التجربة.</p>

<p align="center"><a href="https://www.audarai.com/capture">شاهد الفيديو</a> · <a href="PRIVACY.md">الخصوصية</a> · <a href="ROADMAP.md">خطة التطوير</a> · <a href="https://github.com/orgs/AudarAI/projects/2/views/1">لوحة المشروع</a></p>

## [معاينة المطوّرين · v0.2.0](https://github.com/AudarAI/Audar-Capture/releases/tag/v0.2.0)

[macOS · Apple silicon (.dmg)](https://github.com/AudarAI/Audar-Capture/releases/download/v0.2.0/Audar-Capture-0.2.0-macos-arm64.dmg) · [بصمة ماك SHA-256](https://github.com/AudarAI/Audar-Capture/releases/download/v0.2.0/Audar-Capture-0.2.0-macos-arm64.dmg.sha256) · [Windows x64 (.exe)](https://github.com/AudarAI/Audar-Capture/releases/download/v0.2.0/Audar-Capture-0.2.0-windows-x64-unsigned-preview.exe) · [Linux x86_64 (.AppImage)](https://github.com/AudarAI/Audar-Capture/releases/download/v0.2.0/Audar-Capture-0.2.0-linux-x86_64-preview.AppImage) · [Ubuntu 24.04 (.deb)](https://github.com/AudarAI/Audar-Capture/releases/download/v0.2.0/Audar-Capture-0.2.0-linux-x86_64-preview.deb) · [بصمات ويندوز ولينكس SHA-256](https://github.com/AudarAI/Audar-Capture/releases/download/v0.2.0/SHA256SUMS)

للاختبار فقط. حزمة ويندوز غير موقّعة، وحزمتا لينكس مخصّصتان لتوزيعة أوبونتو 24.04 بمعمارية x86_64. لم تنجح بعض الاختبارات الآلية. حزمة ماك موقّعة بهوية المطوّر وموثّقة من Apple.

## من الكلام إلى الكتابة

ضع المؤشر في حقل الكتابة، واضغط مطوّلًا على مفتاح <kbd>Fn</kbd> وتحدّث. ارفع إصبعك ليُدرج التطبيق النص في موضع المؤشر. ولإملاء نص أطول، يمكنك التحدث من دون الاستمرار في الضغط على المفتاح.

> جرّب إملاء هذه الجملة<br>
> موعدنا يوم الخميس الساعة الثالثة.

## اجتماعات يمكنك الرجوع إليها

سجّل اجتماعًا أو استورد ملفًا صوتيًا أو مرئيًا، ثم راجع النص وعدّل أسماء المتحدثين واطّلع على الملاحظات التي يولّدها الذكاء الاصطناعي. يمكنك التصدير بصيغ TXT وMarkdown وSRT من دون الحاجة إلى جهاز تسجيل خاص.

بدءًا من macOS 14.2، يمكن للتطبيق اقتراح التسجيل عند استخدام تطبيق اجتماعات للميكروفون. وبدءًا من الإصدار 14.4، يمكنك تسجيل صوت الطرف الآخر عبر صوت النظام.

## ترجمة فورية

تابع الترجمة جملةً بجملة في نافذة مستقلة أو على شكل سطور عائمة فوق التطبيقات الأخرى. تُحفظ الجلسات على جهازك للرجوع إليها لاحقًا.

يمكنك أيضًا تفعيل سجل الحافظة والبحث فيه، والتقاط صور للشاشة أو تسجيلها، وتغيير الميكروفون من شريط القوائم.

## أين يُعالَج الصوت؟

على أجهزة ماك المزوّدة بشرائح Apple silicon، يمكنك تنزيل نموذج Audar-ASR-V2-Edge من إعدادات محرّك التعرّف على الكلام للإملاء ونسخ الاجتماعات محليًا. ويمكنك إضافة Audar-Diarization-V1 لتمييز المتحدثين.

تتوفر أيضًا خدمة الإملاء ونسخ الاجتماعات عبر سحابة AudarAI. ويتطلب توليد ملاحظات الاجتماع والترجمة الفورية استخدام السحابة حتى عند نسخ الاجتماع محليًا. تحتاج الخدمات السحابية إلى حساب Audar. راجع [دليل معالجة البيانات](PRIVACY.md).

## البدء

يدعم التطبيق macOS 12 والإصدارات الأحدث. دعم ويندوز ولينكس تجريبي، وبعض الميزات مثل اختصارات النظام وإدراج النص والنوافذ العائمة متاحة حاليًا على ماك فقط. نخطط لدعم الهواتف لاحقًا.

١. على أجهزة ماك المزودة بشريحة Apple، افتح [ملف DMG](https://github.com/AudarAI/Audar-Capture/releases/download/v0.2.0/Audar-Capture-0.2.0-macos-arm64.dmg) واسحب Audar Capture إلى مجلد التطبيقات. راجع [دليل المطوّرين](README.md#installation-and-development) للبناء من المصدر.

٢. سجّل الدخول عند الطلب واسمح باستخدام الميكروفون للتسجيل وميزات تسهيلات الاستخدام لإدراج النص.

٣. اختر محرّك التعرّف على الكلام وجرّب الإملاء في أي حقل نصي.

## شارك في التطوير

نركّز اليوم على التعبير بالصوت وحفظ المحادثات. نخطط لإتاحة مراجعة الأوامر الصوتية قبل تنفيذها، ولا يزال التحقق من أصالة التسجيلات في مرحلة البحث.

اختر مهمة من [لوحة المشروع](https://github.com/orgs/AudarAI/projects/2/views/1) أو [قائمة المهام](https://github.com/AudarAI/Audar-Capture/issues/44)، واترك تعليقًا لتنسيق العمل. راجع [دليل المساهمة](CONTRIBUTING.md) و[مبادئ المنتج](MANIFESTO.md).

## الترخيص

الشيفرة الأصلية لمشروع Audar Capture متاحة بموجب [رخصة Apache 2.0](LICENSE). راجع [تفاصيل الترخيص وحقوق الأطراف الأخرى](README.md#license).

تطوّر [AudarAI](https://audarai.com) هذا التطبيق.

</div>
