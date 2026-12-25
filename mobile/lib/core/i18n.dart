import 'package:flutter/widgets.dart';

import 'format.dart';

/// Interface languages supported across the platform.
/// The poems themselves remain in Arabic.
enum AppLanguage {
  fr('fr', 'Français', 'FR', false),
  en('en', 'English', 'EN', false),
  ar('ar', 'العربية', 'ع', true),
  wo('wo', 'Wolof', 'WO', false);

  const AppLanguage(this.code, this.label, this.shortCode, this.isRtl);

  final String code;
  final String label;
  final String shortCode;
  final bool isRtl;

  /// MaterialLocalizations does not include Wolof ('wo'), so fall back to French
  /// for built-in Material widgets while rendering our Wolof dictionary.
  Locale get materialLocale => this == AppLanguage.wo ? const Locale('fr') : Locale(code);

  static AppLanguage fromCode(String? code) {
    return AppLanguage.values.firstWhere(
      (lang) => lang.code == code,
      orElse: () => AppLanguage.fr,
    );
  }
}

/// Provides translated UI strings for a given [AppLanguage].
class AppStrings {
  const AppStrings(this.language);

  final AppLanguage language;

  String t(String key, [Map<String, String> params = const {}]) {
    final entry = _translations[key];
    var value = entry?[language] ?? entry?[AppLanguage.fr] ?? key;
    for (final param in params.entries) {
      value = value.replaceAll('{${param.key}}', param.value);
    }
    return value;
  }

  String countLabel(int value, String oneKey, String manyKey) {
    return '${formatNumber(value)} ${t(value > 1 ? manyKey : oneKey)}';
  }

  List<String> get searchQuickChips {
    switch (language) {
      case AppLanguage.wo:
        return const ['bismillahi', 'D01K08', "a'oûzou", 'diwan 1', 'xassida'];
      case AppLanguage.en:
        return const ['bismillahi', 'D01K08', "a'oûzou", 'diwan 1', 'quranic', 'acrostic'];
      case AppLanguage.ar:
        return const ['الله', 'D01K08', 'طوبى', 'الشيطان', 'القرآن'];
      case AppLanguage.fr:
        return const ['bismillahi', 'D01K08', "a'oûzou", 'diwan 1', 'coranique', 'acrostiche'];
    }
  }
}

const Map<String, Map<AppLanguage, String>> _translations = {
  // Navigation
  'nav.home': {
    AppLanguage.fr: 'Accueil',
    AppLanguage.en: 'Home',
    AppLanguage.ar: 'الرئيسية',
    AppLanguage.wo: 'Téru bi',
  },
  'menu.diwans': {
    AppLanguage.fr: 'Les diwans',
    AppLanguage.en: 'The diwans',
    AppLanguage.ar: 'الدواوين',
    AppLanguage.wo: 'Diwan yi',
  },
  'menu.search': {
    AppLanguage.fr: 'Recherche',
    AppLanguage.en: 'Search',
    AppLanguage.ar: 'بحث',
    AppLanguage.wo: 'Seet',
  },
  'menu.favorites': {
    AppLanguage.fr: 'Favoris',
    AppLanguage.en: 'Favorites',
    AppLanguage.ar: 'المفضلة',
    AppLanguage.wo: 'Tànneef yi',
  },
  'menu.language': {
    AppLanguage.fr: 'Langue',
    AppLanguage.en: 'Language',
    AppLanguage.ar: 'اللغة',
    AppLanguage.wo: 'Làkk',
  },

  // Home & Cheikh
  'home.epithet': {
    AppLanguage.fr: 'Khadimou Rassoul, le Serviteur du Messager',
    AppLanguage.en: 'Khadimou Rassoul, the Servant of the Messenger',
    AppLanguage.ar: 'خادم الرسول',
    AppLanguage.wo: 'Xaadimu Rasuul, Liggééy katu Yonent bi',
  },
  'home.dates': {
    AppLanguage.fr: 'Mbacké, 1853 – Diourbel, 1927',
    AppLanguage.en: 'Mbacké, 1853 – Diourbel, 1927',
    AppLanguage.ar: 'مباكي ١٨٥٣ – ديوربل ١٩٢٧',
    AppLanguage.wo: 'Mbàkke, 1853 – Jurbel, 1927',
  },
  'home.lede': {
    AppLanguage.fr: 'Théologien, juriste et maître soufi, fondateur de la voie mouride et de la ville de Touba. Ses khassaïdes sont réunies ici dans sept diwans.',
    AppLanguage.en: 'Theologian, jurist and Sufi master, founder of the Mouride way and of the city of Touba. His khassaïdes are gathered here in seven diwans.',
    AppLanguage.ar: 'عالم وفقيه وشيخ صوفي، مؤسس الطريقة المريدية ومدينة طوبى. قصائده مجموعة هنا في سبعة دواوين.',
    AppLanguage.wo: 'Boroom xam-xam, faqiih di ab sëriñ sufiàanké, moo sos yoonu Murid ak dëkkub Tuubaa. Xasidaam yi ñoo nekk fi ci juróom-ñaari diwan.',
  },
  'home.discover': {
    AppLanguage.fr: 'Découvrir les diwans',
    AppLanguage.en: 'Discover the diwans',
    AppLanguage.ar: 'اكتشف الدواوين',
    AppLanguage.wo: 'Xool diwan yi',
  },
  'home.photoAlt': {
    AppLanguage.fr: 'Cheikh Ahmadou Bamba debout, vêtu d\u2019un boubou blanc',
    AppLanguage.en: 'Cheikh Ahmadou Bamba standing, in a white robe',
    AppLanguage.ar: 'الشيخ أحمد بمب واقفًا بثوب أبيض',
    AppLanguage.wo: 'Sëriñ Ahmadu Bamba mu taxaw, sol mbubb mu weex',
  },
  'home.corpusTitle': {
    AppLanguage.fr: 'Le corpus en chiffres',
    AppLanguage.en: 'The corpus in figures',
    AppLanguage.ar: 'المدونة بالأرقام',
    AppLanguage.wo: 'Limub Xassida yi',
  },
  'home.onlineCount': {
    AppLanguage.fr: '{count} déjà en ligne.',
    AppLanguage.en: '{count} already online.',
    AppLanguage.ar: '{count} متاحة الآن.',
    AppLanguage.wo: '{count} jàppandi nañu ci internet.',
  },
  'home.cheikhTitle': {
    AppLanguage.fr: 'Le Cheikh',
    AppLanguage.en: 'The Cheikh',
    AppLanguage.ar: 'الشيخ',
    AppLanguage.wo: 'Sëriñ bi',
  },
  'home.timeline': {
    AppLanguage.fr: 'Les grandes dates',
    AppLanguage.en: 'Key dates',
    AppLanguage.ar: 'أهم التواريخ',
    AppLanguage.wo: 'Bés yu am solo',
  },
  'home.projectTitle': {
    AppLanguage.fr: 'Le projet',
    AppLanguage.en: 'The project',
    AppLanguage.ar: 'المشروع',
    AppLanguage.wo: 'Liggééy bi',
  },
  'home.projectAim': {
    AppLanguage.fr: 'Rassembler les diwans de Cheikh Ahmadou Bamba dans une édition numérique complète et vocalisée, lisible par tous et partout : en arabe comme en caractères latins.',
    AppLanguage.en: 'To gather the diwans of Cheikh Ahmadou Bamba in one complete, vocalised digital edition, readable by everyone and everywhere: in Arabic and in Latin letters.',
    AppLanguage.ar: 'جمع دواوين الشيخ أحمد بمب في نشرة رقمية كاملة مشكولة، يقرؤها الجميع في كل مكان، بالعربية وبالحروف اللاتينية.',
    AppLanguage.wo: 'Dajale diwani Sëriñ Ahmadu Bamba ci benn téere bu dijital bu mat ta ñu maas ko, ku nekk mën ko jàng fu nekk: ci araab walla ci araafu latin.',
  },
  'home.projectText': {
    AppLanguage.fr: 'Les khassaïdes sont récitées, chantées et étudiées chaque jour. Pourtant, beaucoup de lecteurs n\u2019ont accès qu\u2019à des éditions dispersées, souvent sans voyelles. Diwan donne à chaque poème une page, un texte fiable et les outils pour le lire, le retrouver et le partager.',
    AppLanguage.en: 'The khassaïdes are recited, sung and studied every day. Yet many readers only have scattered editions, often without vowels. Diwan gives every poem a page, a reliable text, and the tools to read it, find it and share it.',
    AppLanguage.ar: 'تُنشد القصائد وتُغنى وتُدرس كل يوم، ومع ذلك لا يجد كثير من القراء إلا نشرات متفرقة، أكثرها بلا شكل. يمنح ديوان كل قصيدة صفحةً ونصًّا موثوقًا وأدوات لقراءته والعثور عليه ومشاركته.',
    AppLanguage.wo: 'Xasida yi, ñu ngi leen di woy, di leen jàng bés bu nekk. Waaye ñu bare am nañu rekk téere yu tasaaroo, yu bare amul tekkiin. Diwan dina jox bépp xasida benn xët, mbind mu wóor ak jumtukaay yu ñu koy jànge, seet ak séddale.',
  },
  'home.offers': {
    AppLanguage.fr: 'Ce que vous trouverez ici',
    AppLanguage.en: 'What you will find here',
    AppLanguage.ar: 'ما تجده هنا',
    AppLanguage.wo: 'Li nga fi gis',
  },

  // Figures
  'figure.diwans': {
    AppLanguage.fr: 'Diwans',
    AppLanguage.en: 'Diwans',
    AppLanguage.ar: 'الدواوين',
    AppLanguage.wo: 'Diwan yi',
  },
  'figure.abyat': {
    AppLanguage.fr: 'Abyat',
    AppLanguage.en: 'Abyat',
    AppLanguage.ar: 'الأبيات',
    AppLanguage.wo: 'Bayyit yi',
  },
  'figure.hemistichs': {
    AppLanguage.fr: 'Hémistiches',
    AppLanguage.en: 'Hemistichs',
    AppLanguage.ar: 'الأشطر',
    AppLanguage.wo: 'Xaaj-bayyit yi',
  },
  'figure.words': {
    AppLanguage.fr: 'Mots',
    AppLanguage.en: 'Words',
    AppLanguage.ar: 'الكلمات',
    AppLanguage.wo: 'Baat yi',
  },
  'figure.pages': {
    AppLanguage.fr: 'Pages',
    AppLanguage.en: 'Pages',
    AppLanguage.ar: 'الصفحات',
    AppLanguage.wo: 'Xët yi',
  },

  // Biography
  'bio.1': {
    AppLanguage.fr: 'Cheikh Ahmadou Bamba, de son nom complet Muhammad ibn Muhammad ibn Habiballah, est né en 1853 à Mbacké, une ville fondée par son arrière-grand-père dans le royaume du Baol. Son père, Momar Anta Saly Mbacké, était un savant et un cadi respecté ; sa mère, Mame Diarra Bousso, est vénérée comme une sainte au Sénégal comme en Mauritanie.',
    AppLanguage.en: 'Cheikh Ahmadou Bamba, in full Muhammad ibn Muhammad ibn Habiballah, was born in 1853 in Mbacké, a town founded by his great-grandfather in the kingdom of Baol. His father, Momar Anta Saly Mbacké, was a scholar and a respected judge; his mother, Mame Diarra Bousso, is venerated as a saint in Senegal and in Mauritania.',
    AppLanguage.ar: 'وُلد الشيخ أحمد بمب، واسمه الكامل محمد بن محمد بن حبيب الله، سنة ١٨٥٣ في مباكي، وهي مدينة أسسها جدُّ أبيه في مملكة الباول. كان أبوه مامور أنتا سالي مباكي عالمًا وقاضيًا محترمًا، وأمُّه مام جارا بوسو تُبَجَّل وليةً في السنغال وموريتانيا.',
    AppLanguage.wo: 'Sëriñ Ahmadu Bamba, turam wu mat mooy Muhammad ibn Muhammad ibn Habiballah, juddu na ci 1853 ci Mbàkke, dëkk bu maamam sos ci nguuru Bawol. Baayam, Mómar Anta Sali Mbàkke, boroom xam-xam la woon te àttekat bu ñu teral; ndeyam, Maam Jaara Buso, di kuñu ràññé ci ak mbaax ci Senegaal ak Móritani.',
  },
  'bio.2': {
    AppLanguage.fr: 'Il apprend le Coran dès l\u2019âge de sept ans, puis la théologie, le droit et le soufisme. Très jeune, il met en vers des traités classiques : son Mawâhib al-Quddûs, adaptation en vers d\u2019un traité sur l\u2019unicité divine, entre dans le programme de l\u2019école de son père.',
    AppLanguage.en: 'He learned the Qur\u2019an from the age of seven, then theology, law and Sufism. While still young he put classical treatises into verse: his Mawâhib al-Quddûs, a versification of a treatise on divine oneness, entered the syllabus of his father\u2019s school.',
    AppLanguage.ar: 'حفظ القرآن منذ السابعة، ثم درس العقيدة والفقه والتصوف. وهو صغير نظم متونًا كلاسيكية؛ ودخل كتابه مواهب القدوس، وهو نظم لمتن في التوحيد، برنامجَ مدرسة أبيه.',
    AppLanguage.wo: 'Jàng na Alxuraan ci juróom-ñaari at, ba noppi jàng aqiida, fiqh ak tasawuf. Mu ngi ndaw, mu bind ci taalif téere yu mag; Mawâhib al-Quddûs, taalifam ci tawhiid, dugg na ci jàngale bu daara ju baayam.',
  },
  'bio.3': {
    AppLanguage.fr: 'Après la mort de son père en 1881, il choisit d\u2019éduquer ses disciples par l\u2019élévation spirituelle plutôt que par la seule étude. C\u2019est la naissance de la voie mouride, la Mouridiyya. En 1888, il fonde Touba, un lieu retiré au cœur de la forêt, qui deviendra la ville sainte des mourides.',
    AppLanguage.en: 'After his father\u2019s death in 1881, he chose to educate his disciples through spiritual elevation rather than study alone. This was the birth of the Mouride way, the Mouridiyya. In 1888 he founded Touba, a retreat in the heart of the forest, which would become the holy city of the mourides.',
    AppLanguage.ar: 'بعد وفاة أبيه سنة ١٨٨١ اختار أن يربي مريديه بالتربية الروحية لا بالدرس وحده، فكانت نشأة الطريقة المريدية. وفي سنة ١٨٨٨ أسس طوبى في قلب الغابة، فصارت المدينة المقدسة عند المريدين.',
    AppLanguage.wo: 'Ba baayam faatoo ci 1881, tànn na yar taalibeem ci wàllu ruu, du ci jàng rekk. Loolu mooy njàlbéenu yoonu Murid, Muridiyya. Ci 1888, mu sos Tuubaa ci biir àll bi, mu doon dëkk bu sell bi Murid yi.',
  },
  'bio.4': {
    AppLanguage.fr: 'Son influence grandissante inquiète l\u2019administration coloniale française, bien qu\u2019aucun appel à la guerre ne puisse lui être reproché. Arrêté en 1895, il est exilé sept ans au Gabon, puis quatre ans en Mauritanie, avant d\u2019être placé en résidence surveillée. Il fera de l\u2019anniversaire de son départ en exil un jour d\u2019action de grâce, que les mourides célèbrent encore chaque année.',
    AppLanguage.en: 'His growing influence worried the French colonial administration, although no call to war could be laid at his door. Arrested in 1895, he was exiled seven years to Gabon, then four years to Mauritania, before being placed under house arrest. He turned the anniversary of his departure into a day of thanksgiving, which the mourides still keep every year.',
    AppLanguage.ar: 'أقلق نفوذُه المتنامي الإدارةَ الاستعمارية الفرنسية، مع أنه لم يدعُ يومًا إلى حرب. اعتُقل سنة ١٨٩٥ ونُفي سبع سنين إلى الغابون، ثم أربع سنين إلى موريتانيا، ثم فُرضت عليه الإقامة الجبرية. وجعل ذكرى خروجه إلى المنفى يوم شكر، ما زال المريدون يحتفلون به كل سنة.',
    AppLanguage.wo: 'Doole ju mu am ci askan wi jaaxal na nguuru koloñaal bu Farãs, te musul a woote xare. Ñu jàpp ko ci 1895, mu def juróom-ñaari at ci Gabon, ba noppi ñeenti at ci Móritani, ñu teg ko ci kanam ci kaw teg-i-bët. Mu def bés bi mu génne ci gàddaay bés bu ñu sant Yàlla; Murid yi ñu ngi ko def ba tey at mu nekk.',
  },
  'bio.5': {
    AppLanguage.fr: 'Il s\u2019éteint en 1927 à Diourbel et repose à Touba. Son œuvre, écrite en arabe et en grande partie versifiée, couvre la théologie, le droit, la spiritualité et, surtout, la louange de Dieu et du Prophète.',
    AppLanguage.en: 'He died in 1927 in Diourbel and rests in Touba. His work, written in Arabic and largely in verse, covers theology, law, spirituality and, above all, the praise of God and of the Prophet.',
    AppLanguage.ar: 'تُوفي سنة ١٩٢٧ في ديوربل ويرقد في طوبى. وآثاره، وهي بالعربية وأكثرها منظوم، تشمل العقيدة والفقه والتصوف، وقبل كل شيء مدح الله ورسوله.',
    AppLanguage.wo: 'Faatu na ci 1927 ci Jurbel te mu ngi tëdd ci Tuubaa. Liggéeyam, bu ñu bind ci araab te ëpp ci taalif, ñu ngi ci aqiida, fiqh, tasawuf, te lu ëpp ci sant Yàlla ak mbooleem cant Yonent bi.',
  },
  'bio.source': {
    AppLanguage.fr: 'Biographie rédigée d\u2019après l\u2019article « Ahmadou Bamba » de Wikipédia (CC BY-SA 4.0). Photographie : Wikimedia Commons. Chiffres calculés sur le texte intégral des sept diwans.',
    AppLanguage.en: 'Biography based on the Wikipedia article "Ahmadou Bamba" (CC BY-SA 4.0). Photograph: Wikimedia Commons. Figures counted across the complete text of the seven diwans.',
    AppLanguage.ar: 'السيرة استنادًا إلى مقالة أحمد بمب في ويكيبيديا (CC BY-SA 4.0). الصورة: ويكيميديا كومنز. الأرقام محسوبة على النص الكامل للدواوين السبعة.',
    AppLanguage.wo: 'Dundam jële nañu ko ci téere Wikipedia « Ahmadou Bamba » (CC BY-SA 4.0). Nataal bi: Wikimedia Commons. Lim yi jële nañu ko ci mbooloo mi yépp.',
  },

  // Timeline
  'time.1853': {
    AppLanguage.fr: 'Naissance à Mbacké, dans le royaume du Baol.',
    AppLanguage.en: 'Born in Mbacké, in the kingdom of Baol.',
    AppLanguage.ar: 'وُلد في مباكي بمملكة الباول.',
    AppLanguage.wo: 'Juddu ci Mbàkke, ci nguuru Bawol.',
  },
  'time.1881': {
    AppLanguage.fr: 'Mort de son père. Il reprend son école à Mbacké Cayor.',
    AppLanguage.en: 'His father dies. He takes over the school at Mbacké Cayor.',
    AppLanguage.ar: 'وفاة أبيه، وتولّيه مدرسته في مباكي كاجور.',
    AppLanguage.wo: 'Baayam faatu. Mu jël daara ji ci Mbàkke Kajoor.',
  },
  'time.1888': {
    AppLanguage.fr: 'Fondation de Touba, au cœur de la forêt de Mbaffar.',
    AppLanguage.en: 'Touba is founded, in the heart of the Mbaffar forest.',
    AppLanguage.ar: 'تأسيس طوبى في قلب غابة مبافار.',
    AppLanguage.wo: 'Sosu Tuubaa, ci biir àllu Mbafaar.',
  },
  'time.1895': {
    AppLanguage.fr: 'Arrestation et exil au Gabon, à Mayumba puis à Lambaréné.',
    AppLanguage.en: 'Arrested and exiled to Gabon, at Mayumba then Lambaréné.',
    AppLanguage.ar: 'اعتقاله ونفيه إلى الغابون، في مايومبا ثم لامباريني.',
    AppLanguage.wo: 'Ñu jàpp ko, gàddaay ci Gabon, ci Mayumba ba Lambareene.',
  },
  'time.1902': {
    AppLanguage.fr: 'Retour au Sénégal, accueilli par ses disciples à Dakar.',
    AppLanguage.en: 'Return to Senegal, welcomed by his disciples in Dakar.',
    AppLanguage.ar: 'عودته إلى السنغال واستقبال مريديه له في داكار.',
    AppLanguage.wo: 'Dellusi Senegaal, taalibe yi teeru ko ci Ndakaaru.',
  },
  'time.1903': {
    AppLanguage.fr: 'Nouvel exil, en Mauritanie, pendant quatre ans.',
    AppLanguage.en: 'A second exile, in Mauritania, for four years.',
    AppLanguage.ar: 'نفي ثانٍ إلى موريتانيا أربع سنين.',
    AppLanguage.wo: 'Gàddaay bu ñaareel, ci Móritani, ñeenti at.',
  },
  'time.1907': {
    AppLanguage.fr: 'Résidence surveillée à Thiéyène.',
    AppLanguage.en: 'House arrest at Thiéyène.',
    AppLanguage.ar: 'الإقامة الجبرية في تييين.',
    AppLanguage.wo: 'Teg-i-bët ci Céyeen.',
  },
  'time.1912': {
    AppLanguage.fr: 'Installation à Diourbel, où il vit ses dernières années.',
    AppLanguage.en: 'He settles in Diourbel, where he lives his last years.',
    AppLanguage.ar: 'استقراره في ديوربل حيث عاش آخر سنيه.',
    AppLanguage.wo: 'Mu dëkk ci Jurbel, fa la def at yi mujj.',
  },
  'time.1927': {
    AppLanguage.fr: 'Décès à Diourbel. Il repose à Touba, près de la grande mosquée.',
    AppLanguage.en: 'He dies in Diourbel. He rests in Touba, beside the great mosque.',
    AppLanguage.ar: 'وفاته في ديوربل، ومرقده في طوبى قرب المسجد الكبير.',
    AppLanguage.wo: 'Faatu ci Jurbel. Mu ngi tëdd ci Tuubaa, ci wetu jumaa ju mag ji.',
  },

  // Offers & Steps & Xidma
  'offer.page.t': {
    AppLanguage.fr: 'Une page pour chaque poème',
    AppLanguage.en: 'A page for every poem',
    AppLanguage.ar: 'صفحة لكل قصيدة',
    AppLanguage.wo: 'Benn xët ci bépp xasida',
  },
  'offer.page.d': {
    AppLanguage.fr: 'Le texte entièrement vocalisé, bayt par bayt, sous le nom que lui a donné son auteur.',
    AppLanguage.en: 'The fully vocalised text, bayt by bayt, under the name its author gave it.',
    AppLanguage.ar: 'النص مشكولًا كاملًا، بيتًا بيتًا، تحت الاسم الذي سماه به صاحبه.',
    AppLanguage.wo: 'Mbind mi tekki ba mat, bayt ci bayt, ci turu bi ko boroom bi jox.',
  },
  'offer.latin.t': {
    AppLanguage.fr: 'La transcription en caractères latins',
    AppLanguage.en: 'The transcription in Latin letters',
    AppLanguage.ar: 'النقل بالحروف اللاتينية',
    AppLanguage.wo: 'Bind bu latin bi',
  },
  'offer.latin.d': {
    AppLanguage.fr: 'Pour lire et réciter les khassaïdes sans lire l\u2019écriture arabe.',
    AppLanguage.en: 'To read and recite the khassaïdes without reading the Arabic script.',
    AppLanguage.ar: 'لقراءة القصائد وإنشادها دون قراءة الخط العربي.',
    AppLanguage.wo: 'Ngir jàng ak woy xasida yi te du jàng araafu araab.',
  },
  'offer.pdf.t': {
    AppLanguage.fr: 'Des PDF à télécharger',
    AppLanguage.en: 'PDFs to download',
    AppLanguage.ar: 'ملفات PDF للتحميل',
    AppLanguage.wo: 'PDF yu ñu mën a yeb',
  },
  'offer.pdf.d': {
    AppLanguage.fr: 'Chaque poème prêt à enregistrer, imprimer ou partager en écriture classique ou wolofal.',
    AppLanguage.en: 'Every poem ready to save, print or share in classical or Wolofal script.',
    AppLanguage.ar: 'كل قصيدة جاهزة للحفظ والطباعة والمشاركة بالخط الكلاسيكي أو ولفل.',
    AppLanguage.wo: 'Bépp xasida jàppandi na ngir denc, móol walla séddale ci araab walla wolofal.',
  },
  'offer.search.t': {
    AppLanguage.fr: 'Une recherche dans tout le corpus',
    AppLanguage.en: 'A search across the whole corpus',
    AppLanguage.ar: 'بحث في المدونة كلها',
    AppLanguage.wo: 'Seet ci mbooloo mi yépp',
  },
  'offer.search.d': {
    AppLanguage.fr: 'D\u2019abord dans les noms des poèmes, ensuite dans les vers eux-mêmes.',
    AppLanguage.en: 'First in the names of the poems, then in the verses themselves.',
    AppLanguage.ar: 'أولًا في أسماء القصائد، ثم في الأبيات نفسها.',
    AppLanguage.wo: 'Bu njëkk ci turu xasida yi, ba noppi ci bayt yi ci boppam.',
  },
  'steps.title': {
    AppLanguage.fr: 'Comment le corpus est préparé',
    AppLanguage.en: 'How the corpus is prepared',
    AppLanguage.ar: 'كيف تُعدّ المدونة',
    AppLanguage.wo: 'Ni ñuy waajal mbooloo mi',
  },
  'step.typing.t': { AppLanguage.fr: 'Saisie', AppLanguage.en: 'Typing', AppLanguage.ar: 'الإدخال', AppLanguage.wo: 'Bind' },
  'step.typing.d': {
    AppLanguage.fr: 'Le texte des sept diwans est saisi vers par vers, à partir des recueils imprimés.',
    AppLanguage.en: 'The text of the seven diwans is typed verse by verse, from the printed collections.',
    AppLanguage.ar: 'يُدخل نص الدواوين السبعة بيتًا بيتًا من المجاميع المطبوعة.',
    AppLanguage.wo: 'Mbindu juróom-ñaari diwan yi ñu koy bind bayt ci bayt, jële ko ci téere yu ñu móol.',
  },
  'step.normal.t': { AppLanguage.fr: 'Normalisation', AppLanguage.en: 'Normalisation', AppLanguage.ar: 'التوحيد', AppLanguage.wo: 'Tëraliin' },
  'step.normal.d': {
    AppLanguage.fr: 'Tous les poèmes suivent le même format : un bayt par ligne, ses hémistiches séparés.',
    AppLanguage.en: 'Every poem follows the same shape: one bayt per line, its hemistichs separated.',
    AppLanguage.ar: 'تتبع القصائد كلها الشكل نفسه: بيت في كل سطر وشطراه مفصولان.',
    AppLanguage.wo: 'Xasida yépp ñu ngi topp benn melo: benn bayt ci benn rëdd, xaaj-bit yi ñu leen tàqale.',
  },
  'step.tashkeel.t': { AppLanguage.fr: 'Vocalisation', AppLanguage.en: 'Vocalisation', AppLanguage.ar: 'التشكيل', AppLanguage.wo: 'Tekki' },
  'step.tashkeel.d': {
    AppLanguage.fr: 'Chaque mot reçoit sa vocalisation complète, puis chaque poème est relu à la main.',
    AppLanguage.en: 'Every word receives its full vocalisation, then every poem is read again by hand.',
    AppLanguage.ar: 'يُشكَّل كل كلمة تشكيلًا كاملًا، ثم تُراجع كل قصيدة يدويًا.',
    AppLanguage.wo: 'Bépp baat dina am tekkiinam bu mat, ba noppi ñu seetlu bépp xasida ci loxo.',
  },
  'step.publish.t': { AppLanguage.fr: 'Publication', AppLanguage.en: 'Publication', AppLanguage.ar: 'النشر', AppLanguage.wo: 'Génne' },
  'step.publish.d': {
    AppLanguage.fr: 'Les poèmes relus entrent dans la base de données et paraissent sur le site et l\u2019application.',
    AppLanguage.en: 'The reviewed poems enter the database and appear on the site and in the app.',
    AppLanguage.ar: 'تدخل القصائد المراجَعة قاعدة البيانات وتظهر في الموقع والتطبيق.',
    AppLanguage.wo: 'Xasida yu ñu seetlu ñu ngi dugg ci base bi te feeñ ci sitt bi ak ci aplikaasioŋ bi.',
  },
  'footer.xidma': { AppLanguage.fr: 'Xidma', AppLanguage.en: 'Xidma', AppLanguage.ar: 'الخدمة', AppLanguage.wo: 'Xidma' },
  'footer.xidmaText': {
    AppLanguage.fr: 'Ce projet est mené dans l\u2019esprit du xidma : travailler et servir sans rien attendre en retour, pour l\u2019amour de Dieu et au service de l\u2019œuvre de Cheikh Ahmadou Bamba.',
    AppLanguage.en: 'This project is conducted in the spirit of xidma: working and serving without expecting anything in return, for the love of God and in service to the work of Cheikh Ahmadou Bamba.',
    AppLanguage.ar: 'يُقام هذا المشروع بروح الخدمة: العمل والبذل دون انتظار أي مقابل، حبًّا في الله وخدمةً لآثار الشيخ أحمد بمب.',
    AppLanguage.wo: 'Liggéey bii dañu koy def ci yërmaandey xidma: liggéey ak taxawu te dul séentu dara ci àdduna, ngir bëgg Yàlla ak liggéeyal Sëriñ Ahmadu Bamba.',
  },

  // Diwans & Poems
  'diwans.title': { AppLanguage.fr: 'Les diwans', AppLanguage.en: 'The diwans', AppLanguage.ar: 'الدواوين', AppLanguage.wo: 'Diwan yi' },
  'diwans.intro': {
    AppLanguage.fr: 'Les sept recueils de khassaïdes. Chaque poème y paraît dès qu\u2019il a été relu et importé.',
    AppLanguage.en: 'The seven collections of khassaïdes. Each poem appears as soon as it has been reviewed and imported.',
    AppLanguage.ar: 'مجاميع القصائد السبعة. تظهر كل قصيدة بمجرد مراجعتها وإدخالها.',
    AppLanguage.wo: 'Juróom-ñaari diwaani xasida. Xassida yépp dinañ jàppandi ginnàw bu ñu ko saytoo ba duggal ko.',
  },
  'diwan.label': { AppLanguage.fr: 'Diwan', AppLanguage.en: 'Diwan', AppLanguage.ar: 'ديوان', AppLanguage.wo: 'Diwan' },
  'diwan.poemsOnline': {
    AppLanguage.fr: 'khassaïdes en ligne',
    AppLanguage.en: 'khassaïdes online',
    AppLanguage.ar: 'قصائد متاحة',
    AppLanguage.wo: 'xassida ci kaw internet',
  },
  'diwan.poemOnline': {
    AppLanguage.fr: 'khassida en ligne',
    AppLanguage.en: 'khassida online',
    AppLanguage.ar: 'قصيدة متاحة',
    AppLanguage.wo: 'xasida ci kaw internet',
  },
  'diwan.none': {
    AppLanguage.fr: 'Aucune khassida en ligne',
    AppLanguage.en: 'No khassida online yet',
    AppLanguage.ar: 'لا توجد قصيدة بعد',
    AppLanguage.wo: 'Amul xasida ba tey',
  },
  'diwan.abyatOnline': {
    AppLanguage.fr: 'Abyat en ligne',
    AppLanguage.en: 'Abyat online',
    AppLanguage.ar: 'الأبيات المتاحة',
    AppLanguage.wo: 'Abyaat ci internet',
  },
  'diwan.abyatTotal': {
    AppLanguage.fr: 'Abyat du diwan',
    AppLanguage.en: 'Abyat in the diwan',
    AppLanguage.ar: 'أبيات الديوان',
    AppLanguage.wo: 'Abyaat yu diwan bi',
  },
  'diwan.searchLabel': {
    AppLanguage.fr: 'Chercher une khassida par son nom ou numéro',
    AppLanguage.en: 'Search a khassida by name or number',
    AppLanguage.ar: 'ابحث عن قصيدة باسمها أو رقمها',
    AppLanguage.wo: 'Seet xasida ci turam walla nimaroom',
  },
  'diwan.searchHint': {
    AppLanguage.fr: 'اكتب اسم القصيدة',
    AppLanguage.en: 'اكتب اسم القصيدة',
    AppLanguage.ar: 'اكتب اسم القصيدة',
    AppLanguage.wo: 'اكتب اسم القصيدة',
  },
  'diwan.noMatch': {
    AppLanguage.fr: 'Aucune khassida ne porte ce nom.',
    AppLanguage.en: 'No khassida bears that name.',
    AppLanguage.ar: 'لا توجد قصيدة بهذا الاسم.',
    AppLanguage.wo: 'Amul xasida bu tudd noonu.',
  },
  'diwan.emptyText': {
    AppLanguage.fr: 'Aucune khassida de ce diwan n\u2019est encore en ligne. Chaque poème relu et importé dans la base apparaît ici automatiquement.',
    AppLanguage.en: 'No khassida of this diwan is online yet. Every poem reviewed and imported into the database appears here automatically.',
    AppLanguage.ar: 'لم تنشر بعد أي قصيدة من هذا الديوان. كل قصيدة تُراجع وتُدخل تظهر هنا تلقائيًا.',
    AppLanguage.wo: 'Amul ba tey xasida bu diwan bii ci kaw internet. Bépp xasida bu ñu seetlu dina fi feeñ ci boppam.',
  },
  'diwan.countsError': {
    AppLanguage.fr: 'Le nombre de poèmes en ligne n\u2019a pas pu être chargé.',
    AppLanguage.en: 'Online poem counts could not be loaded.',
    AppLanguage.ar: 'تعذّر تحميل عدد القصائد المتاحة.',
    AppLanguage.wo: 'Limub xasida yi mënul yeb.',
  },

  'detail.poemsCount': { AppLanguage.fr: 'khassaïdes', AppLanguage.en: 'khassaïdes', AppLanguage.ar: 'قصائد', AppLanguage.wo: 'xasida' },
  'detail.singlePoem': { AppLanguage.fr: 'khassida', AppLanguage.en: 'khassida', AppLanguage.ar: 'قصيدة', AppLanguage.wo: 'xasida' },
  'poem.label': { AppLanguage.fr: 'Khassida', AppLanguage.en: 'Khassida', AppLanguage.ar: 'قصيدة', AppLanguage.wo: 'Xasida' },
  'poem.abyat': { AppLanguage.fr: 'abyat', AppLanguage.en: 'abyat', AppLanguage.ar: 'أبيات', AppLanguage.wo: 'abyaat' },
  'poem.acrostic': { AppLanguage.fr: 'Acrostiche', AppLanguage.en: 'Acrostic', AppLanguage.ar: 'أكروستيش', AppLanguage.wo: 'Akrostish' },
  'poem.acrosticNote': {
    AppLanguage.fr: 'Acrostiche : les premières lettres des abyat, en rouge, forment le nom du poème.',
    AppLanguage.en: 'Acrostic: the first letters of the abyat, in red, spell the name of the poem.',
    AppLanguage.ar: 'أكروستيش: أوائل حروف الأبيات، بالأحمر، تكوّن اسم القصيدة.',
    AppLanguage.wo: 'Akrostish: araaf yu njëkk yu abyaat yi, ci xonq, ñoo bind turu xasida gui.',
  },
  'poem.showTranscription': {
    AppLanguage.fr: 'Afficher la transcription',
    AppLanguage.en: 'Show transcription',
    AppLanguage.ar: 'إظهار النقل بالحروف اللاتينية',
    AppLanguage.wo: 'Wone bind bu latin bi',
  },
  'poem.hideTranscription': {
    AppLanguage.fr: 'Masquer la transcription',
    AppLanguage.en: 'Hide transcription',
    AppLanguage.ar: 'إخفاء النقل بالحروف اللاتينية',
    AppLanguage.wo: 'Nëbb bind bu latin bi',
  },
  'poem.transcriptionSub': {
    AppLanguage.fr: 'En caractères latins, sous chaque ligne',
    AppLanguage.en: 'In Latin letters, below each line',
    AppLanguage.ar: 'بالحروف اللاتينية تحت كل سطر',
    AppLanguage.wo: 'Ci araafu latin, ci suufu bépp rëdd',
  },
  'poem.previous': { AppLanguage.fr: 'Khassida précédente', AppLanguage.en: 'Previous khassida', AppLanguage.ar: 'القصيدة السابقة', AppLanguage.wo: 'Xasida bi jiitu' },
  'poem.next': { AppLanguage.fr: 'Khassida suivante', AppLanguage.en: 'Next khassida', AppLanguage.ar: 'القصيدة التالية', AppLanguage.wo: 'Xasida bi topp' },

  'script.classic': { AppLanguage.fr: 'Classique', AppLanguage.en: 'Classical', AppLanguage.ar: 'كلاسيكي', AppLanguage.wo: 'Araab bu mag' },
  'script.wolofal': { AppLanguage.fr: 'Wolofal', AppLanguage.en: 'Wolofal', AppLanguage.ar: 'ولفل', AppLanguage.wo: 'Wolofal' },
  'script.label': { AppLanguage.fr: 'Style d\u2019écriture', AppLanguage.en: 'Writing style', AppLanguage.ar: 'نمط الخط', AppLanguage.wo: 'Melo wu mbind mi' },

  'section.muqaddima': { AppLanguage.fr: 'Ouverture', AppLanguage.en: 'Opening', AppLanguage.ar: 'المقدمة', AppLanguage.wo: 'Ubbite' },
  'section.title': { AppLanguage.fr: 'Nom du poème', AppLanguage.en: 'Name of the poem', AppLanguage.ar: 'اسم القصيدة', AppLanguage.wo: 'Turu xasida bi' },
  'section.matn': { AppLanguage.fr: 'Abyat', AppLanguage.en: 'Abyat', AppLanguage.ar: 'الأبيات', AppLanguage.wo: 'Abyaat' },
  'section.khatima': { AppLanguage.fr: 'Clôture', AppLanguage.en: 'Closing', AppLanguage.ar: 'الخاتمة', AppLanguage.wo: 'Muj' },

  // Reader toolbar & PDF & Share
  'reader.options': { AppLanguage.fr: 'Options de lecture', AppLanguage.en: 'Reading options', AppLanguage.ar: 'خيارات القراءة', AppLanguage.wo: 'Tànneefu njàng' },
  'reader.themeLabel': { AppLanguage.fr: 'Thème', AppLanguage.en: 'Theme', AppLanguage.ar: 'النمط', AppLanguage.wo: 'Melo' },
  'reader.themeLight': { AppLanguage.fr: 'Clair', AppLanguage.en: 'Light', AppLanguage.ar: 'فاتح', AppLanguage.wo: 'Leer' },
  'reader.themeSepia': { AppLanguage.fr: 'Sépia', AppLanguage.en: 'Sepia', AppLanguage.ar: 'دافئ', AppLanguage.wo: 'Tàng' },
  'reader.themeDark': { AppLanguage.fr: 'Sombre', AppLanguage.en: 'Dark', AppLanguage.ar: 'داكن', AppLanguage.wo: 'Lëndëm' },
  'reader.fontSizeLabel': { AppLanguage.fr: 'Taille du texte', AppLanguage.en: 'Text size', AppLanguage.ar: 'حجم الخط', AppLanguage.wo: 'Dayo wu mbind mi' },
  'reader.zoomIn': { AppLanguage.fr: 'Agrandir le texte', AppLanguage.en: 'Zoom in', AppLanguage.ar: 'تكبير النص', AppLanguage.wo: 'Magal mbind mi' },
  'reader.zoomOut': { AppLanguage.fr: 'Réduire le texte', AppLanguage.en: 'Zoom out', AppLanguage.ar: 'تصغير النص', AppLanguage.wo: 'Waññi mbind mi' },
  'reader.downloadPdf': { AppLanguage.fr: 'PDF', AppLanguage.en: 'PDF', AppLanguage.ar: 'PDF', AppLanguage.wo: 'PDF' },
  'reader.downloadTitle': { AppLanguage.fr: 'Télécharger ou partager le PDF', AppLanguage.en: 'Download or share PDF', AppLanguage.ar: 'تحميل أو مشاركة PDF', AppLanguage.wo: 'Yeb walla séddale PDF bi' },
  'reader.shareText': { AppLanguage.fr: 'Partager le texte', AppLanguage.en: 'Share text', AppLanguage.ar: 'مشاركة النص', AppLanguage.wo: 'Séddale mbind mi' },
  'reader.openPdfBrowser': { AppLanguage.fr: 'Ouvrir le PDF dans le navigateur', AppLanguage.en: 'Open PDF in browser', AppLanguage.ar: 'فتح PDF في المتصفح', AppLanguage.wo: 'Ubbi PDF ci nawigateer bi' },
  'reader.addToFavorites': { AppLanguage.fr: 'Ajouter aux favoris', AppLanguage.en: 'Add to favorites', AppLanguage.ar: 'إضافة للمفضلة', AppLanguage.wo: 'Duggal ci tànneef yi' },
  'reader.removeFromFavorites': { AppLanguage.fr: 'Retirer des favoris', AppLanguage.en: 'Remove from favorites', AppLanguage.ar: 'إزالة من المفضلة', AppLanguage.wo: 'Dindi ci tànneef yi' },
  'reader.addedFavorite': { AppLanguage.fr: 'Ajouté aux favoris.', AppLanguage.en: 'Added to favorites.', AppLanguage.ar: 'تمت الإضافة إلى المفضلة.', AppLanguage.wo: 'Dugg na ci tànneef yi.' },
  'reader.removedFavorite': { AppLanguage.fr: 'Retiré des favoris.', AppLanguage.en: 'Removed from favorites.', AppLanguage.ar: 'تمت الإزالة من المفضلة.', AppLanguage.wo: 'Dindi nañu ko ci tànneef yi.' },
  'pdf.generating': { AppLanguage.fr: 'Génération du PDF en cours…', AppLanguage.en: 'Generating PDF…', AppLanguage.ar: 'جارٍ إنشاء ملف PDF…', AppLanguage.wo: 'Mu ngi waajal PDF bi…' },
  'pdf.error': { AppLanguage.fr: 'Impossible de générer le PDF.', AppLanguage.en: 'Unable to generate PDF.', AppLanguage.ar: 'تعذّر إنشاء ملف PDF.', AppLanguage.wo: 'Mënul waajal PDF bi.' },

  // Pagination
  'pagination.prev': { AppLanguage.fr: 'Précédent', AppLanguage.en: 'Previous', AppLanguage.ar: 'السابق', AppLanguage.wo: 'Bi jiitu' },
  'pagination.next': { AppLanguage.fr: 'Suivant', AppLanguage.en: 'Next', AppLanguage.ar: 'التالي', AppLanguage.wo: 'Bi topp' },
  'pagination.page': { AppLanguage.fr: 'Page', AppLanguage.en: 'Page', AppLanguage.ar: 'صفحة', AppLanguage.wo: 'Xët' },
  'pagination.of': { AppLanguage.fr: 'sur', AppLanguage.en: 'of', AppLanguage.ar: 'من', AppLanguage.wo: 'ci' },
  'pagination.showing': {
    AppLanguage.fr: 'Affichage des khassaïdes {start} à {end} sur {total}',
    AppLanguage.en: 'Showing khassaïdes {start} to {end} of {total}',
    AppLanguage.ar: 'عرض القصائد من {start} إلى {end} من أصل {total}',
    AppLanguage.wo: 'Wone xasida yi jóoge {start} ba {end} ci {total}',
  },

  // Search
  'search.title': { AppLanguage.fr: 'Recherche dans le Diwan', AppLanguage.en: 'Search in Diwan', AppLanguage.ar: 'البحث في الديوان', AppLanguage.wo: 'Seet ci Diwan bi' },
  'search.desc': {
    AppLanguage.fr: 'Recherchez parmi les poèmes, versets, transcriptions phonétiques et thèmes des sept diwans.',
    AppLanguage.en: 'Search across poems, verses, phonetic transcriptions and themes of the seven diwans.',
    AppLanguage.ar: 'ابحث بين القصائد والأبيات والنقل الصوتي وموضوعات الدواوين السبعة.',
    AppLanguage.wo: 'Seet ci biir xasida yi, bayt yi, bindu latin yi ak téem yu juróom-ñaari diwan yi.',
  },
  'search.placeholder': {
    AppLanguage.fr: 'Poème, vers, code (D01K08), thème…',
    AppLanguage.en: 'Poem, verse, code (D01K08), theme…',
    AppLanguage.ar: 'قصيدة، بيت، رمز (D01K08)، موضوع…',
    AppLanguage.wo: 'Xasida, bayt, kood (D01K08), téem…',
  },
  'search.action': { AppLanguage.fr: 'Rechercher', AppLanguage.en: 'Search', AppLanguage.ar: 'بحث', AppLanguage.wo: 'Seet' },
  'search.scopeAll': { AppLanguage.fr: 'Tout le corpus', AppLanguage.en: 'All corpus', AppLanguage.ar: 'كل المدونة', AppLanguage.wo: 'Mbooleem dajale gi' },
  'search.scopeTitles': { AppLanguage.fr: 'Titres', AppLanguage.en: 'Titles', AppLanguage.ar: 'العناوين', AppLanguage.wo: 'Koj yi' },
  'search.scopeVerses': { AppLanguage.fr: 'Versets & abyat', AppLanguage.en: 'Verses & abyat', AppLanguage.ar: 'الأبيات', AppLanguage.wo: 'Bayt yi' },
  'search.allDiwans': { AppLanguage.fr: 'Tous les 7 diwans', AppLanguage.en: 'All 7 diwans', AppLanguage.ar: 'كل الدواوين السبعة', AppLanguage.wo: 'Juróom-ñaari diwan yépp' },
  'search.quickSuggestions': { AppLanguage.fr: 'Suggestions rapides', AppLanguage.en: 'Quick suggestions', AppLanguage.ar: 'اقتراحات سريعة', AppLanguage.wo: 'Tànneef yu gaaw' },
  'search.resultsSingle': { AppLanguage.fr: 'résultat trouvé', AppLanguage.en: 'result found', AppLanguage.ar: 'نتيجة موجودة', AppLanguage.wo: 'résultat gisnañu ko' },
  'search.resultsPlural': { AppLanguage.fr: 'résultats trouvés', AppLanguage.en: 'results found', AppLanguage.ar: 'نتائج موجودة', AppLanguage.wo: 'résultats gisnañu leen' },
  'search.noResults': { AppLanguage.fr: 'Aucun résultat trouvé', AppLanguage.en: 'No results found', AppLanguage.ar: 'لم يتم العثور على نتائج', AppLanguage.wo: 'Gisuñu dara' },
  'search.noMatchText': {
    AppLanguage.fr: 'Essayez avec une autre orthographe, en arabe ou avec le numéro de diwan.',
    AppLanguage.en: 'Try another spelling, in Arabic or with diwan number.',
    AppLanguage.ar: 'جرب تهجئة أخرى أو بالعربية أو برقم الديوان.',
    AppLanguage.wo: 'Jéemaat beneen mbindin, ci làkku araab walla nimarowu diwan.',
  },
  'search.matchTitle': { AppLanguage.fr: 'Titre correspondant', AppLanguage.en: 'Matching title', AppLanguage.ar: 'عنوان مطابق', AppLanguage.wo: 'Koj bu dëppoo' },
  'search.matchVerse': { AppLanguage.fr: 'Vers correspondant', AppLanguage.en: 'Matching verse', AppLanguage.ar: 'بيت مطابق', AppLanguage.wo: 'Bayt bu dëppoo' },
  'search.welcomeTitle': { AppLanguage.fr: 'Conseils de recherche', AppLanguage.en: 'Search tips', AppLanguage.ar: 'إرشادات البحث', AppLanguage.wo: 'Digle ngir seet' },
  'search.tip1Title': { AppLanguage.fr: 'Par mot ou verset', AppLanguage.en: 'By word or verse', AppLanguage.ar: 'بالكلمة أو البيت', AppLanguage.wo: 'Ci baat walla bayt' },
  'search.tip1Text': {
    AppLanguage.fr: 'Tapez un mot en arabe (ex : ربنا) ou en transcription phonétique (ex : bismillahi, a\u2019ouzou).',
    AppLanguage.en: 'Type a word in Arabic (e.g. ربنا) or in phonetic transcription (e.g. bismillahi, a\u2019ouzou).',
    AppLanguage.ar: 'اكتب كلمة بالعربية (مثل: ربنا) أو بالنقل الصوتي (مثل: bismillahi، a\u2019ouzou).',
    AppLanguage.wo: 'Bindal baat ci araab (misaal: ربنا) walla ci bindu latin (misaal: bismillahi, a\u2019ouzou).',
  },
  'search.tip2Title': { AppLanguage.fr: 'Par code ou numéro', AppLanguage.en: 'By code or number', AppLanguage.ar: 'بالرمز أو الرقم', AppLanguage.wo: 'Ci kood walla nimaro' },
  'search.tip2Text': {
    AppLanguage.fr: 'Accédez directement à un poème par son code (ex : D01K08) ou son numéro.',
    AppLanguage.en: 'Access a poem directly by its code (e.g. D01K08) or its number.',
    AppLanguage.ar: 'الوصول المباشر إلى القصيدة برمزها (مثل: D01K08) أو رقمها.',
    AppLanguage.wo: 'Dugg ci xasida ci koodam (misaal: D01K08) walla nimaroom.',
  },
  'search.tip3Title': { AppLanguage.fr: 'Par thème ou diwan', AppLanguage.en: 'By theme or diwan', AppLanguage.ar: 'بالموضوع أو الديوان', AppLanguage.wo: 'Ci téem walla diwan' },
  'search.tip3Text': {
    AppLanguage.fr: 'Recherchez par thématique : coranique, éloge, acrostiche, ou par nom de diwan.',
    AppLanguage.en: 'Search by theme: quranic, praise, acrostic, or by diwan name.',
    AppLanguage.ar: 'ابحث حسب الموضوع: قرآني، مدح، أكروستيش، أو باسم الديوان.',
    AppLanguage.wo: 'Seetal ci téem: alxuraan, amdah, akrostish, walla ci turu diwan.',
  },
  'search.minLength': {
    AppLanguage.fr: 'Saisissez au moins 2 caractères pour lancer la recherche.',
    AppLanguage.en: 'Enter at least 2 characters to search.',
    AppLanguage.ar: 'أدخل حرفين على الأقل للبحث.',
    AppLanguage.wo: 'Bindal ñaari araaf ba mu man a seet.',
  },

  // Favorites
  'fav.title': { AppLanguage.fr: 'Mes favoris', AppLanguage.en: 'My favorites', AppLanguage.ar: 'مفضلاتي', AppLanguage.wo: 'Sama tànneef yi' },
  'fav.desc': {
    AppLanguage.fr: 'Retrouvez ici les khassaïdes que vous avez enregistrées pour les relire à tout moment.',
    AppLanguage.en: 'Find here the khassaïdes you bookmarked to read them again at any time.',
    AppLanguage.ar: 'تجد هنا القصائد التي أضفتها إلى مفضلاتك لقراءتها في أي وقت.',
    AppLanguage.wo: 'Gisal fi xasida yi nga tànn ngir mën leen a jàngaat bés bu nekk.',
  },
  'fav.export': { AppLanguage.fr: 'Partager la liste', AppLanguage.en: 'Share list', AppLanguage.ar: 'مشاركة القائمة', AppLanguage.wo: 'Séddale lim bi' },
  'fav.clear': { AppLanguage.fr: 'Vider les favoris', AppLanguage.en: 'Clear favorites', AppLanguage.ar: 'مسح المفضلة', AppLanguage.wo: 'Dindi lépp' },
  'fav.clearConfirm': {
    AppLanguage.fr: 'Voulez-vous vraiment effacer tous vos favoris ?',
    AppLanguage.en: 'Are you sure you want to clear all your favorites?',
    AppLanguage.ar: 'هل أنت متأكد من مسح جميع مفضلاتك؟',
    AppLanguage.wo: 'Ndax dëgg-dëgg bëgg nga dindi sa tànneef yépp?',
  },
  'fav.emptyTitle': { AppLanguage.fr: 'Aucune khassida dans vos favoris', AppLanguage.en: 'No khassida in your favorites', AppLanguage.ar: 'لا توجد قصائد في مفضلاتك', AppLanguage.wo: 'Amul xasida ci sa tànneef yi' },
  'fav.emptyText': {
    AppLanguage.fr: 'Parcourez les diwans et touchez le cœur pour enregistrer vos khassaïdes préférées.',
    AppLanguage.en: 'Browse the diwans and tap the heart icon to save your favorite poems.',
    AppLanguage.ar: 'تصفح الدواوين واضغط على أيقونة القلب لحفظ قصائدك المفضلة.',
    AppLanguage.wo: 'Seetal ci diwan yi te bës xol bi ngir denc sa xasida yu am solo.',
  },
  'fav.browse': { AppLanguage.fr: 'Parcourir les diwans', AppLanguage.en: 'Browse diwans', AppLanguage.ar: 'تصفح الدواوين', AppLanguage.wo: 'Seet diwan yi' },
  'fav.searchPlaceholder': { AppLanguage.fr: 'Filtrer mes favoris…', AppLanguage.en: 'Filter my favorites…', AppLanguage.ar: 'تصفية مفضلاتي…', AppLanguage.wo: 'Séddale sama tànneef…' },
  'fav.noMatch': { AppLanguage.fr: 'Aucune khassida favorite ne correspond à ce filtre.', AppLanguage.en: 'No favorite khassida matches this filter.', AppLanguage.ar: 'لا توجد قصيدة مفضلة تطابق هذا البحث.', AppLanguage.wo: 'Amul xasida bu dëppoo ak li ngay seet.' },
  'fav.exportedTitle': { AppLanguage.fr: 'Mes Khassaïdes favorites - Diwan', AppLanguage.en: 'My Favorite Khassaïdes - Diwan', AppLanguage.ar: 'قصائدي المفضلة - ديوان', AppLanguage.wo: 'Sama Xasida yi ma tànn - Diwan' },
  'action.cancel': { AppLanguage.fr: 'Annuler', AppLanguage.en: 'Cancel', AppLanguage.ar: 'إلغاء', AppLanguage.wo: 'Bàyyi' },
  'action.confirm': { AppLanguage.fr: 'Confirmer', AppLanguage.en: 'Confirm', AppLanguage.ar: 'تأكيد', AppLanguage.wo: 'Dëggal' },

  // Errors & Offline cache
  'state.retry': { AppLanguage.fr: 'Réessayer', AppLanguage.en: 'Try again', AppLanguage.ar: 'أعد المحاولة', AppLanguage.wo: 'Jéemaat' },
  'error.notFound': { AppLanguage.fr: 'Introuvable', AppLanguage.en: 'Not found', AppLanguage.ar: 'غير موجود', AppLanguage.wo: 'Gisuñu ko' },
  'error.loadFailed': { AppLanguage.fr: 'Chargement impossible', AppLanguage.en: 'Unable to load', AppLanguage.ar: 'تعذّر التحميل', AppLanguage.wo: 'Mënul yeb' },
  'error.diwanNotFound': { AppLanguage.fr: 'Ce diwan n\u2019existe pas.', AppLanguage.en: 'This diwan does not exist.', AppLanguage.ar: 'هذا الديوان غير موجود.', AppLanguage.wo: 'Diwan bii amul.' },
  'error.poemNotFound': {
    AppLanguage.fr: 'Ce poème n\u2019est pas encore en ligne. Il paraîtra ici dès qu\u2019il aura été relu et importé.',
    AppLanguage.en: 'This poem is not online yet. It will appear here once reviewed and imported.',
    AppLanguage.ar: 'هذه القصيدة ليست متاحة بعد. ستظهر هنا بعد مراجعتها وإدخالها.',
    AppLanguage.wo: 'Xasida bii nekkagul ci kaw internet. Dina fi feeñ bu ñu ko seetlu te duggal ko.',
  },
  'offline.banner': {
    AppLanguage.fr: 'Mode hors-ligne : version enregistrée affichée.',
    AppLanguage.en: 'Offline mode: showing cached copy.',
    AppLanguage.ar: 'وضع عدم الاتصال: يتم عرض النسخة المحفوظة.',
    AppLanguage.wo: 'Amul internet: wone koppi bi ñu denc.',
  },

  // Settings
  'settings.title': { AppLanguage.fr: 'Paramètres', AppLanguage.en: 'Settings', AppLanguage.ar: 'الإعدادات', AppLanguage.wo: 'Jëfandikukaay yi' },
  'settings.languageTitle': { AppLanguage.fr: 'Langue de l\u2019interface', AppLanguage.en: 'Interface language', AppLanguage.ar: 'لغة الواجهة', AppLanguage.wo: 'Làkku aplikaasioŋ bi' },
  'settings.languageDesc': {
    AppLanguage.fr: 'Les khassaïdes restent toujours en arabe.',
    AppLanguage.en: 'The khassaïdes always remain in Arabic.',
    AppLanguage.ar: 'تبقى القصائد دائمًا بالعربية.',
    AppLanguage.wo: 'Xasida yi dañuy des ci araab saa su nekk.',
  },
  'settings.readingTitle': { AppLanguage.fr: 'Lecture & Apparence', AppLanguage.en: 'Reading & Appearance', AppLanguage.ar: 'القراءة والمظهر', AppLanguage.wo: 'Njàng ak Melo' },
  'settings.cacheTitle': { AppLanguage.fr: 'Cache hors-ligne', AppLanguage.en: 'Offline cache', AppLanguage.ar: 'التخزين دون اتصال', AppLanguage.wo: 'Dencug hors-ligne' },
  'settings.cacheCount': {
    AppLanguage.fr: '{count} khassaïde(s) enregistrée(s) pour la lecture hors-ligne.',
    AppLanguage.en: '{count} khassaïde(s) cached for offline reading.',
    AppLanguage.ar: '{count} قصيدة محفوظة للقراءة دون اتصال.',
    AppLanguage.wo: '{count} xasida denc nañu ko ngir jàng ko su internet amul.',
  },
  'settings.cacheClear': { AppLanguage.fr: 'Vider le cache', AppLanguage.en: 'Clear cache', AppLanguage.ar: 'مسح التخزين المؤقت', AppLanguage.wo: 'Dindi denc mi' },
  'settings.cacheCleared': { AppLanguage.fr: 'Cache vidé.', AppLanguage.en: 'Cache cleared.', AppLanguage.ar: 'تم مسح التخزين المؤقت.', AppLanguage.wo: 'Denc mi dindiku na.' },
  'settings.serverTitle': { AppLanguage.fr: 'Adresse du serveur', AppLanguage.en: 'Server address', AppLanguage.ar: 'عنوان الخادم', AppLanguage.wo: 'Adresub serwóor bi' },
  'settings.serverDesc': {
    AppLanguage.fr: 'L\u2019application lit les poèmes depuis l\u2019API Django. Pendant le développement, indiquez ici l\u2019adresse de l\u2019ordinateur qui fait tourner le backend.',
    AppLanguage.en: 'The app reads poems from the Django API. During development, enter the address of the computer running the backend.',
    AppLanguage.ar: 'يقرأ التطبيق القصائد من واجهة برمجة Django. أثناء التطوير، أدخل هنا عنوان الحاسوب الذي يشغّل الخادم.',
    AppLanguage.wo: 'Aplikaasioŋ bi mu ngi jàng xasida yi ci API Django. Ci jamono liggéey bi, bindal fi adresub ordinatëër bi.',
  },
  'settings.apiLabel': { AppLanguage.fr: 'Adresse de l\u2019API', AppLanguage.en: 'API address', AppLanguage.ar: 'عنوان الواجهة البرمجية', AppLanguage.wo: 'Adresub API bi' },
  'settings.androidChip': { AppLanguage.fr: 'Émulateur Android', AppLanguage.en: 'Android Emulator', AppLanguage.ar: 'محاكي أندرويد', AppLanguage.wo: 'Emilatëër Android' },
  'settings.iosChip': { AppLanguage.fr: 'Simulateur iOS', AppLanguage.en: 'iOS Simulator', AppLanguage.ar: 'محاكي iOS', AppLanguage.wo: 'Similatëër iOS' },
  'settings.defaultChip': { AppLanguage.fr: 'Valeur par défaut', AppLanguage.en: 'Default value', AppLanguage.ar: 'القيمة الافتراضية', AppLanguage.wo: 'Li ñu tëraloon' },
  'settings.test': { AppLanguage.fr: 'Tester la connexion', AppLanguage.en: 'Test connection', AppLanguage.ar: 'اختبار الاتصال', AppLanguage.wo: 'Seet lëkkaloo gi' },
  'settings.testing': { AppLanguage.fr: 'Test…', AppLanguage.en: 'Testing…', AppLanguage.ar: 'جارٍ الاختبار…', AppLanguage.wo: 'Mu ngi seet…' },
  'settings.save': { AppLanguage.fr: 'Enregistrer', AppLanguage.en: 'Save', AppLanguage.ar: 'حفظ', AppLanguage.wo: 'Denc' },
  'settings.saved': { AppLanguage.fr: 'Adresse enregistrée.', AppLanguage.en: 'Address saved.', AppLanguage.ar: 'تم حفظ العنوان.', AppLanguage.wo: 'Adres bi dencu na.' },
  'settings.testSuccess': {
    AppLanguage.fr: 'Connexion réussie : {count} en ligne.',
    AppLanguage.en: 'Connection succeeded: {count} online.',
    AppLanguage.ar: 'نجح الاتصال: {count} متاحة.',
    AppLanguage.wo: 'Lëkkaloo gi baax na: {count} ci internet.',
  },
  'settings.realPhoneTitle': { AppLanguage.fr: 'Téléphone réel', AppLanguage.en: 'Physical phone', AppLanguage.ar: 'هاتف فعلي', AppLanguage.wo: 'Telefon bu dëgg' },
  'settings.realPhoneSteps': {
    AppLanguage.fr: '1. Téléphone et ordinateur sur le même Wi-Fi.\n'
        '2. Sur l\u2019ordinateur : python manage.py runserver 0.0.0.0:8000\n'
        '3. Ajouter l\u2019adresse IP de l\u2019ordinateur à DJANGO_ALLOWED_HOSTS.\n'
        '4. Ici : http://<adresse IP>:8000/api/v1',
    AppLanguage.en: '1. Phone and computer on the same Wi-Fi.\n'
        '2. On the computer: python manage.py runserver 0.0.0.0:8000\n'
        '3. Add the computer\u2019s IP address to DJANGO_ALLOWED_HOSTS.\n'
        '4. Here: http://<IP address>:8000/api/v1',
    AppLanguage.ar: '1. الهاتف والحاسوب على نفس شبكة Wi-Fi.\n'
        '2. على الحاسوب: python manage.py runserver 0.0.0.0:8000\n'
        '3. أضف عنوان IP للحاسوب إلى DJANGO_ALLOWED_HOSTS.\n'
        '4. هنا: http://<IP>:8000/api/v1',
    AppLanguage.wo: '1. Telefon bi ak ordinatëër bi ci benn Wi-Fi.\n'
        '2. Ci ordinatëër bi: python manage.py runserver 0.0.0.0:8000\n'
        '3. Yokk IP ordinatëër bi ci DJANGO_ALLOWED_HOSTS.\n'
        '4. Fi: http://<IP>:8000/api/v1',
  },

  // Daily reading & resume
  'daily.resumeTitle': {
    AppLanguage.fr: 'Reprendre la lecture',
    AppLanguage.en: 'Resume reading',
    AppLanguage.ar: 'استكمال القراءة',
    AppLanguage.wo: 'Kontine njàng mi',
  },
  'daily.resumeAction': {
    AppLanguage.fr: 'Reprendre',
    AppLanguage.en: 'Resume',
    AppLanguage.ar: 'متابعة',
    AppLanguage.wo: 'Kontine',
  },
  'daily.baytProgress': {
    AppLanguage.fr: 'Bayt {current} / {total}',
    AppLanguage.en: 'Bayt {current} / {total}',
    AppLanguage.ar: 'البيت {current} / {total}',
    AppLanguage.wo: 'Bayt {current} / {total}',
  },
  'daily.ofTheDay': {
    AppLanguage.fr: 'Khassida du jour',
    AppLanguage.en: 'Khassida of the day',
    AppLanguage.ar: 'قصيدة اليوم',
    AppLanguage.wo: 'Xasida bu bés bi',
  },
  'daily.readNow': {
    AppLanguage.fr: 'Lire maintenant',
    AppLanguage.en: 'Read now',
    AppLanguage.ar: 'اقرأ الآن',
    AppLanguage.wo: 'Jàng leegi',
  },
  'daily.dismiss': {
    AppLanguage.fr: 'Masquer',
    AppLanguage.en: 'Dismiss',
    AppLanguage.ar: 'إخفاء',
    AppLanguage.wo: 'Nëbb',
  },

  // Recitation mode
  'recite.mode': {
    AppLanguage.fr: 'Mode récitation',
    AppLanguage.en: 'Recitation mode',
    AppLanguage.ar: 'وضع التلاوة',
    AppLanguage.wo: 'Melo wu jàng',
  },
  'recite.exit': {
    AppLanguage.fr: 'Quitter',
    AppLanguage.en: 'Exit',
    AppLanguage.ar: 'خروج',
    AppLanguage.wo: 'Génn',
  },
  'recite.play': {
    AppLanguage.fr: 'Défiler',
    AppLanguage.en: 'Auto-scroll',
    AppLanguage.ar: 'تمرير تلقائي',
    AppLanguage.wo: 'Doox',
  },
  'recite.pause': {
    AppLanguage.fr: 'Pause',
    AppLanguage.en: 'Pause',
    AppLanguage.ar: 'إيقاف مؤقت',
    AppLanguage.wo: 'Taxaw',
  },
  'recite.speed': {
    AppLanguage.fr: 'Vitesse',
    AppLanguage.en: 'Speed',
    AppLanguage.ar: 'السرعة',
    AppLanguage.wo: 'Gaawaay',
  },
  'recite.screenAwake': {
    AppLanguage.fr: 'Écran actif',
    AppLanguage.en: 'Screen awake',
    AppLanguage.ar: 'الشاشة نشطة',
    AppLanguage.wo: 'Ekraan bi ubbi na',
  },

  // Per-bayt actions
  'bayt.actionsTitle': {
    AppLanguage.fr: 'Bayt {n}',
    AppLanguage.en: 'Bayt {n}',
    AppLanguage.ar: 'البيت {n}',
    AppLanguage.wo: 'Bayt {n}',
  },
  'bayt.copy': {
    AppLanguage.fr: 'Copier le bayt',
    AppLanguage.en: 'Copy bayt',
    AppLanguage.ar: 'نسخ البيت',
    AppLanguage.wo: 'Duppi bayt bi',
  },
  'bayt.copied': {
    AppLanguage.fr: 'Bayt copié !',
    AppLanguage.en: 'Bayt copied!',
    AppLanguage.ar: 'تم نسخ البيت!',
    AppLanguage.wo: 'Bayt bi duppiku na!',
  },
  'bayt.share': {
    AppLanguage.fr: 'Partager le bayt',
    AppLanguage.en: 'Share bayt',
    AppLanguage.ar: 'مشاركة البيت',
    AppLanguage.wo: 'Séddale bayt bi',
  },
  'bayt.bookmarkHere': {
    AppLanguage.fr: 'Reprendre ici',
    AppLanguage.en: 'Resume from here',
    AppLanguage.ar: 'الاستكمال من هنا',
    AppLanguage.wo: 'Kontine fii',
  },
  'bayt.bookmarked': {
    AppLanguage.fr: 'Position de lecture enregistrée (bayt {n}).',
    AppLanguage.en: 'Reading position saved (bayt {n}).',
    AppLanguage.ar: 'تم حفظ موضع القراءة (البيت {n}).',
    AppLanguage.wo: 'Bérébu njàng bi dencu na (bayt {n}).',
  },
  'bayt.longPressHint': {
    AppLanguage.fr: 'Appui long sur un bayt pour copier, partager ou marquer votre position.',
    AppLanguage.en: 'Long-press any bayt to copy, share or save your reading spot.',
    AppLanguage.ar: 'اضغط مطولًا على أي بيت للنسخ أو المشاركة أو حفظ موضعك.',
    AppLanguage.wo: 'Bësal bu yàgg ci bayt ngir duppi, séddale walla denc sa béréb.',
  },

  // Offline mode
  'offline.downloadDiwan': {
    AppLanguage.fr: 'Télécharger hors-ligne',
    AppLanguage.en: 'Download offline',
    AppLanguage.ar: 'تنزيل للقراءة دون إنترنت',
    AppLanguage.wo: 'Yeb ngir jàng ci biir àll',
  },
  'offline.downloading': {
    AppLanguage.fr: 'Téléchargement…',
    AppLanguage.en: 'Downloading…',
    AppLanguage.ar: 'جارٍ التنزيل…',
    AppLanguage.wo: 'Yeb gi ngi dox…',
  },
  'offline.downloadingProgress': {
    AppLanguage.fr: 'Téléchargement : {done} / {total}',
    AppLanguage.en: 'Downloading: {done} / {total}',
    AppLanguage.ar: 'جارٍ التنزيل: {done} / {total}',
    AppLanguage.wo: 'Yeb gi: {done} / {total}',
  },
  'offline.savedCount': {
    AppLanguage.fr: '{saved} / {total} disponibles hors-ligne',
    AppLanguage.en: '{saved} / {total} available offline',
    AppLanguage.ar: '{saved} / {total} متاحة دون إنترنت',
    AppLanguage.wo: '{saved} / {total} dencu nañu ci biir àll',
  },
  'offline.ready': {
    AppLanguage.fr: 'Diwan disponible hors-ligne',
    AppLanguage.en: 'Diwan available offline',
    AppLanguage.ar: 'الديوان متاح دون إنترنت',
    AppLanguage.wo: 'Diwan bi jàppandi na ci biir àll',
  },
  'offline.removeDiwan': {
    AppLanguage.fr: 'Retirer',
    AppLanguage.en: 'Remove',
    AppLanguage.ar: 'إزالة',
    AppLanguage.wo: 'Màbb',
  },
  'offline.savePoem': {
    AppLanguage.fr: 'Hors-ligne',
    AppLanguage.en: 'Offline',
    AppLanguage.ar: 'حفظ دون إنترنت',
    AppLanguage.wo: 'Denc',
  },
  'offline.savedPoem': {
    AppLanguage.fr: 'Enregistré hors-ligne',
    AppLanguage.en: 'Saved offline',
    AppLanguage.ar: 'محفوظ دون إنترنت',
    AppLanguage.wo: 'Dencu na',
  },
  'offline.downloadFavorites': {
    AppLanguage.fr: 'Enregistrer les favoris hors-ligne',
    AppLanguage.en: 'Save favorites offline',
    AppLanguage.ar: 'حفظ المفضلة دون إنترنت',
    AppLanguage.wo: 'Denc tànneef yi',
  },
  'offline.favoritesReady': {
    AppLanguage.fr: 'Tous vos favoris sont disponibles hors-ligne.',
    AppLanguage.en: 'All your favorites are available offline.',
    AppLanguage.ar: 'جميع مفضلاتك متاحة دون إنترنت.',
    AppLanguage.wo: 'Sa tànneef yépp jàppandi nañu ci biir àll.',
  },
  'offline.searchBanner': {
    AppLanguage.fr: 'Mode hors-ligne : recherche dans vos {count} khassaïdes enregistrées.',
    AppLanguage.en: 'Offline mode: searching across your {count} saved khassaïdes.',
    AppLanguage.ar: 'وضع عدم الاتصال: البحث في {count} قصيدة محفوظة.',
    AppLanguage.wo: 'Dox ci biir àll: seet ci sa {count} xasida yi dencu.',
  },
  'offline.storageSize': {
    AppLanguage.fr: 'Espace utilisé : {size}',
    AppLanguage.en: 'Storage used: {size}',
    AppLanguage.ar: 'المساحة المستخدمة: {size}',
    AppLanguage.wo: 'Béréb bu jëfandikoo: {size}',
  },
  'offline.pinnedCount': {
    AppLanguage.fr: '{count} épinglée(s) (jamais effacées automatiquement)',
    AppLanguage.en: '{count} pinned (never evicted automatically)',
    AppLanguage.ar: '{count} مثبتة (لا تُحذف تلقائيًا)',
    AppLanguage.wo: '{count} teg ci kow (duñu leen far)',
  },
  'offline.diwanSavedBadge': {
    AppLanguage.fr: '{count} hors-ligne',
    AppLanguage.en: '{count} offline',
    AppLanguage.ar: '{count} محفوظة',
    AppLanguage.wo: '{count} dencu',
  },
  'offline.downloadDone': {
    AppLanguage.fr: '{count} khassaïde(s) enregistrée(s) hors-ligne.',
    AppLanguage.en: '{count} khassaïde(s) saved offline.',
    AppLanguage.ar: 'تم حفظ {count} قصيدة دون إنترنت.',
    AppLanguage.wo: '{count} xasida dencu nañu.',
  },
  'offline.removed': {
    AppLanguage.fr: 'Retiré du stockage hors-ligne.',
    AppLanguage.en: 'Removed from offline storage.',
    AppLanguage.ar: 'تمت الإزالة من التخزين دون إنترنت.',
    AppLanguage.wo: 'Dindi nañu ko ci dencu bi.',
  },
  'offline.clearConfirm': {
    AppLanguage.fr: 'Supprimer aussi vos {count} khassaïdes enregistrées hors-ligne ?',
    AppLanguage.en: 'Also delete your {count} khassaïdes saved offline?',
    AppLanguage.ar: 'هل تريد أيضًا حذف {count} قصيدة محفوظة دون إنترنت؟',
    AppLanguage.wo: 'Ndax bëgg nga far itam sa {count} xasida yi dencu ?',
  },

  // Premium reader, Hifz, jump, cards, wirds, backup
  'reader.themeAmoled': {
    AppLanguage.fr: 'AMOLED',
    AppLanguage.en: 'AMOLED',
    AppLanguage.ar: 'أموليد',
    AppLanguage.wo: 'AMOLED',
  },
  'reader.spacingLabel': {
    AppLanguage.fr: 'Interligne',
    AppLanguage.en: 'Spacing',
    AppLanguage.ar: 'التباعد',
    AppLanguage.wo: 'Diggante',
  },
  'reader.spacingCompact': {
    AppLanguage.fr: 'Compact',
    AppLanguage.en: 'Compact',
    AppLanguage.ar: 'ضيق',
    AppLanguage.wo: 'Dàq',
  },
  'reader.spacingNormal': {
    AppLanguage.fr: 'Normal',
    AppLanguage.en: 'Normal',
    AppLanguage.ar: 'عادي',
    AppLanguage.wo: 'Yemale',
  },
  'reader.spacingRelaxed': {
    AppLanguage.fr: 'Aéré',
    AppLanguage.en: 'Relaxed',
    AppLanguage.ar: 'واسع',
    AppLanguage.wo: 'Yaatu',
  },
  'hifz.label': {
    AppLanguage.fr: 'Mémorisation (Hifz)',
    AppLanguage.en: 'Memorization (Hifz)',
    AppLanguage.ar: 'الحفظ',
    AppLanguage.wo: 'Hifz',
  },
  'hifz.off': {
    AppLanguage.fr: 'Désactivé',
    AppLanguage.en: 'Off',
    AppLanguage.ar: 'إيقاف',
    AppLanguage.wo: 'Fey',
  },
  'hifz.hideSecond': {
    AppLanguage.fr: 'Masquer ajz',
    AppLanguage.en: 'Hide 2nd',
    AppLanguage.ar: 'إخفاء العجز',
    AppLanguage.wo: 'Nëbb 2e',
  },
  'hifz.hideAll': {
    AppLanguage.fr: 'Tout masquer',
    AppLanguage.en: 'Hide all',
    AppLanguage.ar: 'إخفاء الكل',
    AppLanguage.wo: 'Nëbb lépp',
  },
  'hifz.revealAll': {
    AppLanguage.fr: 'Tout révéler',
    AppLanguage.en: 'Reveal all',
    AppLanguage.ar: 'إظهار الكل',
    AppLanguage.wo: 'Wone lépp',
  },
  'hifz.tapToReveal': {
    AppLanguage.fr: 'Toucher pour révéler',
    AppLanguage.en: 'Tap to reveal',
    AppLanguage.ar: 'اضغط للإظهار',
    AppLanguage.wo: 'Bësal ngir gis',
  },
  'jump.title': {
    AppLanguage.fr: 'Aller au bayt',
    AppLanguage.en: 'Jump to bayt',
    AppLanguage.ar: 'الانتقال إلى البيت',
    AppLanguage.wo: 'Dem ci bayt',
  },
  'jump.placeholder': {
    AppLanguage.fr: 'Numéro du bayt',
    AppLanguage.en: 'Bayt number',
    AppLanguage.ar: 'رقم البيت',
    AppLanguage.wo: 'Nimero bayt bi',
  },
  'jump.go': {
    AppLanguage.fr: 'Aller',
    AppLanguage.en: 'Go',
    AppLanguage.ar: 'انتقال',
    AppLanguage.wo: 'Dem',
  },
  'jump.acrosticSummary': {
    AppLanguage.fr: 'Sommaire acrostiche',
    AppLanguage.en: 'Acrostic index',
    AppLanguage.ar: 'فهرس التوشيح',
    AppLanguage.wo: 'Acrostiche',
  },
  'card.create': {
    AppLanguage.fr: 'Créer une carte calligraphique',
    AppLanguage.en: 'Create share card',
    AppLanguage.ar: 'إنشاء بطاقة فنية',
    AppLanguage.wo: 'Def nataalu bayt',
  },
  'card.title': {
    AppLanguage.fr: 'Carte calligraphique',
    AppLanguage.en: 'Calligraphic card',
    AppLanguage.ar: 'بطاقة فنية',
    AppLanguage.wo: 'Nataalu bayt',
  },
  'card.themeEmerald': {
    AppLanguage.fr: 'Émeraude',
    AppLanguage.en: 'Emerald',
    AppLanguage.ar: 'زمردي',
    AppLanguage.wo: 'Wért',
  },
  'card.themeParchment': {
    AppLanguage.fr: 'Parchemin',
    AppLanguage.en: 'Parchment',
    AppLanguage.ar: 'رق',
    AppLanguage.wo: 'Parchemin',
  },
  'card.themeAmoled': {
    AppLanguage.fr: 'AMOLED',
    AppLanguage.en: 'AMOLED',
    AppLanguage.ar: 'ليلي',
    AppLanguage.wo: 'Guddi',
  },
  'card.includeTranscription': {
    AppLanguage.fr: 'Inclure la transcription',
    AppLanguage.en: 'Include transcription',
    AppLanguage.ar: 'تضمين النطق اللاتيني',
    AppLanguage.wo: 'Yemale transcription',
  },
  'card.share': {
    AppLanguage.fr: 'Partager la carte',
    AppLanguage.en: 'Share card',
    AppLanguage.ar: 'مشاركة البطاقة',
    AppLanguage.wo: 'Séddale nataal bi',
  },
  'bayt.saveNote': {
    AppLanguage.fr: 'Enregistrer / Note',
    AppLanguage.en: 'Save / Note',
    AppLanguage.ar: 'حفظ / ملاحظة',
    AppLanguage.wo: 'Denc / Bind',
  },
  'bayt.notePlaceholder': {
    AppLanguage.fr: 'Votre note personnelle sur ce bayt…',
    AppLanguage.en: 'Your personal note on this bayt…',
    AppLanguage.ar: 'ملاحظتك الشخصية حول هذا البيت…',
    AppLanguage.wo: 'Sa xalaat ci bayt bii…',
  },
  'bayt.savedInNotes': {
    AppLanguage.fr: 'Bayt enregistré dans vos notes.',
    AppLanguage.en: 'Bayt saved to your notes.',
    AppLanguage.ar: 'تم حفظ البيت في ملاحظاتك.',
    AppLanguage.wo: 'Bayt bi dencu na ci sa bind.',
  },
  'wird.tab': {
    AppLanguage.fr: 'Mes Wirds',
    AppLanguage.en: 'My Wirds',
    AppLanguage.ar: 'أورادي',
    AppLanguage.wo: 'Wird yi',
  },
  'wird.poemsTab': {
    AppLanguage.fr: 'Khassaïdes',
    AppLanguage.en: 'Khassaïdes',
    AppLanguage.ar: 'القصائد',
    AppLanguage.wo: 'Xasida yi',
  },
  'wird.notesTab': {
    AppLanguage.fr: 'Bayts & Notes',
    AppLanguage.en: 'Notes',
    AppLanguage.ar: 'الأبيات',
    AppLanguage.wo: 'Bind',
  },
  'wird.addToWird': {
    AppLanguage.fr: 'Ajouter à un Wird',
    AppLanguage.en: 'Add to Wird',
    AppLanguage.ar: 'إضافة إلى ورد',
    AppLanguage.wo: 'Yokk ci Wird',
  },
  'wird.newListPlaceholder': {
    AppLanguage.fr: 'Nom du wird (ex. Soir)…',
    AppLanguage.en: 'Wird name (e.g. Evening)…',
    AppLanguage.ar: 'اسم الورد…',
    AppLanguage.wo: 'Turub wird bi…',
  },
  'wird.create': {
    AppLanguage.fr: 'Créer',
    AppLanguage.en: 'Create',
    AppLanguage.ar: 'إنشاء',
    AppLanguage.wo: 'Sos',
  },
  'wird.empty': {
    AppLanguage.fr: 'Aucune khassida dans ce wird.',
    AppLanguage.en: 'No khassida in this wird.',
    AppLanguage.ar: 'لا توجد قصائد في هذا الورد.',
    AppLanguage.wo: 'Amul xasida ci wird bii.',
  },
  'wird.streak': {
    AppLanguage.fr: 'Série : {count} j',
    AppLanguage.en: 'Streak: {count} d',
    AppLanguage.ar: 'السلسلة: {count} يوم',
    AppLanguage.wo: 'Séri: {count} f',
  },
  'wird.deleteList': {
    AppLanguage.fr: 'Supprimer',
    AppLanguage.en: 'Delete',
    AppLanguage.ar: 'حذف',
    AppLanguage.wo: 'Far',
  },
  'wird.noNotes': {
    AppLanguage.fr: 'Aucun bayt enregistré avec note pour le moment.',
    AppLanguage.en: 'No saved bayts or notes yet.',
    AppLanguage.ar: 'لا توجد أبيات محفوظة بعد.',
    AppLanguage.wo: 'Amul bayt walla bind bu dencu.',
  },
  'filter.all': {
    AppLanguage.fr: 'Tous',
    AppLanguage.en: 'All',
    AppLanguage.ar: 'الكل',
    AppLanguage.wo: 'Yépp',
  },
  'filter.acrostic': {
    AppLanguage.fr: 'Acrostiches',
    AppLanguage.en: 'Acrostics',
    AppLanguage.ar: 'موشحة',
    AppLanguage.wo: 'Acrostiche',
  },
  'filter.short': {
    AppLanguage.fr: '≤ 30',
    AppLanguage.en: '≤ 30',
    AppLanguage.ar: '≤ ٣٠',
    AppLanguage.wo: '≤ 30',
  },
  'filter.medium': {
    AppLanguage.fr: '31–100',
    AppLanguage.en: '31–100',
    AppLanguage.ar: '٣١–١٠٠',
    AppLanguage.wo: '31–100',
  },
  'filter.long': {
    AppLanguage.fr: '> 100',
    AppLanguage.en: '> 100',
    AppLanguage.ar: '> ١٠٠',
    AppLanguage.wo: '> 100',
  },
  'filter.offline': {
    AppLanguage.fr: 'Hors-ligne',
    AppLanguage.en: 'Offline',
    AppLanguage.ar: 'محفوظة',
    AppLanguage.wo: 'Dencu',
  },
  'search.history': {
    AppLanguage.fr: 'Recherches récentes',
    AppLanguage.en: 'Recent searches',
    AppLanguage.ar: 'البحث الأخير',
    AppLanguage.wo: 'Seet yi mujj',
  },
  'search.clearHistory': {
    AppLanguage.fr: 'Effacer',
    AppLanguage.en: 'Clear',
    AppLanguage.ar: 'مسح',
    AppLanguage.wo: 'Far',
  },
  'backup.title': {
    AppLanguage.fr: 'Sauvegarde & transfert',
    AppLanguage.en: 'Backup & transfer',
    AppLanguage.ar: 'النسخ الاحتياطي',
    AppLanguage.wo: 'Sauvegarde',
  },
  'backup.desc': {
    AppLanguage.fr: 'Exportez ou importez vos favoris, notes, wirds et réglages sans créer de compte.',
    AppLanguage.en: 'Export or import your favorites, notes, wirds and settings without an account.',
    AppLanguage.ar: 'صدّر أو استورد مفضلاتك وملاحظاتك وأورادك وإعداداتك دون حساب.',
    AppLanguage.wo: 'Génn walla dugal sa tànneef, bind, wird ak tektal.',
  },
  'backup.export': {
    AppLanguage.fr: 'Exporter (JSON)',
    AppLanguage.en: 'Export (JSON)',
    AppLanguage.ar: 'تصدير',
    AppLanguage.wo: 'Génn',
  },
  'backup.import': {
    AppLanguage.fr: 'Importer (JSON)',
    AppLanguage.en: 'Import (JSON)',
    AppLanguage.ar: 'استيراد',
    AppLanguage.wo: 'Dugal',
  },
  'backup.importHint': {
    AppLanguage.fr: 'Collez ici votre sauvegarde JSON…',
    AppLanguage.en: 'Paste your JSON backup here…',
    AppLanguage.ar: 'الصق هنا نسخة JSON…',
    AppLanguage.wo: 'Teg fii sa JSON…',
  },
  'backup.exported': {
    AppLanguage.fr: 'Sauvegarde copiée et prête à partager.',
    AppLanguage.en: 'Backup copied and ready to share.',
    AppLanguage.ar: 'تم نسخ النسخة الاحتياطية.',
    AppLanguage.wo: 'Sauvegarde duppiku na.',
  },
  'backup.imported': {
    AppLanguage.fr: 'Données importées avec succès.',
    AppLanguage.en: 'Data imported successfully.',
    AppLanguage.ar: 'تم استيراد البيانات بنجاح.',
    AppLanguage.wo: 'Mbind yi duggu nañu.',
  },
  'backup.invalid': {
    AppLanguage.fr: 'Format JSON invalide.',
    AppLanguage.en: 'Invalid JSON format.',
    AppLanguage.ar: 'تنسيق JSON غير صالح.',
    AppLanguage.wo: 'JSON bi baaxul.',
  },
};
