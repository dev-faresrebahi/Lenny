# ARCHITECTURE

وثيقة معمارية أولية. التقنية النهائية مؤجلة إلى مرحلة البحث التقني على Mac.

## الطبقات
1. Presentation/UI.
2. Domain/Business Logic.
3. Audio Engine.
4. Library/Metadata.
5. Persistence/Database.
6. Import/Export.
7. Theme System.
8. Platform Integrations.
9. Diagnostics/Logging.

## مسؤوليات الطبقات
- Presentation: كل ما يظهر للمستخدم، SwiftUI، RTL، Dynamic Type.
- Domain: القواعد، الحالات، عمليات Queue وPlaylists.
- Audio Engine: التشغيل، جلسة الصوت، التكامل مع النظام.
- Library/Metadata: قراءة الوسوم، الفهرسة، البحث.
- Persistence: قاعدة بيانات محلية، إعدادات، نسخ احتياطي.
- Import/Export: استيراد الملفات، M3U، نسخ احتياطي.
- Theme: ألوان، شفافية، ضبابية، حركة.
- Platform: شاشة القفل، مركز التحكم، Apple Watch.
- Diagnostics: سجل محلي، معلومات الملف، حالة المكتبة.

## نموذج البيانات الأولي
- Track: id، filePath، title، artist، album، albumArtist، genre، year، trackNumber، discNumber، composer، duration، format، sampleRate، bitDepth، channels، dateAdded، lastPlayed، playCount، favorite، rating، missing.
- Album: id، title، artist، artworkPath.
- Artist: id، name.
- Playlist: id، name، trackIds مرتبة، dateCreated، dateModified.
- QueueState: currentTrackId، positionSeconds، orderedIds.
- Theme: id، mode، accentColor، transparency، blur، motionLevel.
- Setting: key، value.
- PlaybackState: persisted position، shuffle state، repeat mode.

## التخزين والاستمرارية
- قاعدة بيانات محلية (SQLite أو ما يكافئها) للفهرسة والبحث.
- ملفات إعدادات محلية للثيم والتفضيلات.
- ملف حالة التشغيل لاستعادة Queue والموضع.
- فهارس على: title، artist، album، genre، year.
- ترحيل إصدارات قاعدة البيانات مع حفظ الإصدار.
- نسخ احتياطي محلي دوري اختياري.
- استعادة مع التحقق من السلامة.

## الاستيراد
- Files picker رسمي.
- تقدم وإلغاء.
- اكتشاف التكرار.
- توضيح مرجع الملف الأصلي مقابل النسخة داخل التطبيق.
- عدم تعديل الملف الأصلي دون تأكيد.
- التعامل مع الملف المفقود.

## محرك الصوت
- AVPlayer للملفات المحلية.
- AVAudioSession للجلسة والمقاطعات.
- MPNowPlayingInfoCenter وMPRemoteCommandCenter.
- طبقة Queue وRepeat وShuffle منفصلة.
- استعادة الحالة بعد التعطل.
- تفاصيل التحقق في docs/AUDIO_ENGINE.md.

## التكامل مع النظام
- شاشة القفل ومركز التحكم.
- أوامر السماعات.
- Apple Watch عبر WatchConnectivity.
- تفاصيل المنصات في docs/PLATFORM_MATRIX.md.

## التشخيص
- سجل محلي بلا إرسال خارجي.
- معلومات الملف التقنية.
- حالة المكتبة والملفات المفقودة.

## قواعد معمارية
- فصل المحرك عن الواجهة.
- عدم تشغيل Visualizer خارج الشاشة المرئية.
- معالجة الصور خارج خيط الواجهة.
- لا خدمات إنترنت للوظائف الأساسية.
- لا حذف أو تعديل ملفات المستخدم دون تأكيد.
- لا يبدأ الكود قبل استكمال البحث التقني.

## قرار تقني مؤجل
اختيار Stack النهائي (Swift/SwiftUI كخيار أساسي محتمل) يؤجل إلى مرحلة البحث التقني ومقارنة المتطلبات. أي مكتبة صوت خارجية تحتاج فحص ترخيص وتوافق مع كل منصة.
