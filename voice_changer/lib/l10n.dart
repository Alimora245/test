import 'package:flutter/widgets.dart';

import 'free_voice.dart';
import 'media_tools.dart';

/// All the app's text, in Arabic and English.
class S {
  const S(this.isArabic);

  final bool isArabic;

  static const supported = [Locale('ar'), Locale('en')];

  static S of(BuildContext context) =>
      S(Localizations.localeOf(context).languageCode == 'ar');

  String _t(String ar, String en) => isArabic ? ar : en;

  // App
  String get appTitle => _t('مغيّر الصوت', 'Voice Changer');
  String get tagline => _t('حوّل صوتك في أي فيديو إلى صوت شخص آخر',
      'Turn your voice in any video into someone else\'s');

  // Settings sheet
  String get settings => _t('الإعدادات', 'Settings');
  String get language => _t('اللغة', 'Language');
  String get theme => _t('المظهر', 'Appearance');
  String get themeSystem => _t('تلقائي', 'Auto');
  String get themeLight => _t('فاتح', 'Light');
  String get themeDark => _t('داكن', 'Dark');
  String get languageSystem => _t('لغة الجهاز', 'Device');

  // Step 1: the voice
  String get stepVoice => _t('الصوت الجديد', 'The new voice');
  String get voiceHelp => _t(
      'سجّل أو اختر مقطعاً لصاحب الصوت من ١٠ إلى ٢٥ ثانية، يتكلم فيه بوضوح بدون موسيقى أو ضجة.',
      'Pick a 10–25 second clip of the person speaking clearly, with no music or noise.');
  String get noSample => _t('لم تختر تسجيلاً بعد', 'No recording chosen yet');
  String get pickSample => _t('اختر تسجيل الصوت', 'Choose a voice recording');
  String get changeSample => _t('غيّر التسجيل', 'Change recording');
  String get consent => _t('صاحب هذا الصوت يعرف ويوافق على استخدام صوته',
      'The owner of this voice knows and agrees to its use');
  String get advanced => _t('إعدادات متقدمة', 'Advanced settings');
  String get hfToken => _t('توكن Hugging Face (مجاني)', 'Hugging Face token (free)');
  String get hfTokenHelp => _t(
      'يعطيك وقت تحويل أكثر كل يوم. من huggingface.co ← Settings ← Access Tokens',
      'Gives you more conversion time per day. huggingface.co → Settings → Access Tokens');
  String get serviceUrl => _t('رابط الخدمة', 'Service URL');
  String get serviceUrlHelp =>
      _t('اتركه فارغاً لاستخدام Seed-VC', 'Leave empty to use Seed-VC');

  // Step 2: the video
  String get stepVideo => _t('الفيديو', 'The video');
  String get fromGallery => _t('من المعرض', 'Gallery');
  String get recordVideo => _t('صوّر الآن', 'Record');
  String get videoHelp => _t('الأفضل فيديو أقل من دقيقة تتكلم فيه بوضوح.',
      'Best: a video under a minute where you speak clearly.');

  // Step 3: convert
  String get stepConvert => _t('السحر', 'The magic');
  String get convert => _t('غيّر صوتي', 'Change my voice');
  String get needSample => _t('اختر تسجيل الصوت في الخطوة ١.', 'Choose a voice recording in step 1.');
  String get needConsent =>
      _t('أكّد موافقة صاحب الصوت في الخطوة ١.', 'Confirm the voice owner agrees in step 1.');
  String get needVideo => _t('اختر فيديو في الخطوة ٢.', 'Choose a video in step 2.');
  String get extracting => _t('أستخرج الصوت من الفيديو…', 'Taking the sound out of the video…');
  String get converting => _t('أحوّل صوتك… قد يأخذ دقيقة أو أكثر',
      'Changing your voice… this can take a minute or more');
  String get merging => _t('أركّب الصوت الجديد على الفيديو…', 'Putting the new voice on the video…');
  String stepOf(int n) => _t('الخطوة $n من ٣', 'Step $n of 3');
  String get done => _t('تم! شغّل الفيديو واسمع صوتك الجديد', 'Done! Play the video to hear your new voice');
  String get save => _t('احفظ في المعرض', 'Save to gallery');
  String get saved => _t('محفوظ', 'Saved');
  String get savedMessage => _t('تم حفظ الفيديو في المعرض ✅', 'Video saved to your gallery ✅');
  String get saveFailed => _t('تعذّر حفظ الفيديو', 'Couldn\'t save the video');
  String get newVideo => _t('فيديو جديد', 'New video');

  // Errors
  String get noInternet => _t('لا يوجد اتصال بالإنترنت.', 'No internet connection.');
  String unknownError(Object e) => _t('حدث خطأ: $e', 'Something went wrong: $e');

  String freeVoiceError(FreeVoiceError e) => switch (e) {
        FreeVoiceError.asleep => _t(
            'الخدمة المجانية نائمة أو تبدأ الآن. جرّب بعد دقيقة أو دقيقتين.',
            'The free service is asleep or starting. Try again in a minute or two.'),
        FreeVoiceError.unreachable => _t(
            'تعذّر الوصول إلى الخدمة المجانية. تأكد من الرابط والإنترنت.',
            'Couldn\'t reach the free service. Check the URL and your internet.'),
        FreeVoiceError.noEndpoint => _t(
            'هذه الخدمة لا تحوّل الصوت بملفين (صوتك والصوت المرجعي). جرّب رابطاً آخر.',
            'This service has no two-file voice conversion. Try another URL.'),
        FreeVoiceError.upload => _t('تعذّر رفع الملف إلى الخدمة.', 'Couldn\'t upload the file.'),
        FreeVoiceError.rejected => _t('الخدمة رفضت الطلب.', 'The service refused the request.'),
        FreeVoiceError.noAudio => _t('الخدمة لم ترجع صوتاً.', 'The service returned no audio.'),
        FreeVoiceError.download =>
          _t('تعذّر تنزيل الصوت المحوّل.', 'Couldn\'t download the changed voice.'),
        FreeVoiceError.quota => _t(
            'انتهى الحد المجاني اليومي. جرّب غداً، أو أضف توكن Hugging Face مجانياً في الإعدادات المتقدمة.',
            'The free daily limit is used up. Try tomorrow, or add a free Hugging Face token in advanced settings.'),
        FreeVoiceError.serviceError => _t(
            'الخدمة رجعت خطأ. جرّب فيديو أقصر أو حاول بعد قليل.',
            'The service returned an error. Try a shorter video or try again soon.'),
        FreeVoiceError.noResult => _t('الخدمة لم ترجع نتيجة.', 'The service returned no result.'),
      };

  String mediaError(MediaError e) => switch (e) {
        MediaError.extract => _t('تعذّر استخراج الصوت من الفيديو. هل في الفيديو صوت؟',
            'Couldn\'t take the sound out of the video. Does it have sound?'),
        MediaError.merge => _t('تعذّر تركيب الصوت الجديد على الفيديو.',
            'Couldn\'t put the new voice on the video.'),
      };
}
