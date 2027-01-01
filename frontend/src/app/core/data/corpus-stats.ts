import { Bayt, CorpusStats } from '../models/corpus.model';

/**
 * Every diwan and book of the platform (same numbers and figures as backend seed_diwans.py).
 * Typed text (diwans 1-6 and al-Foulk): figures computed on diwan_corpus_complet.docx.
 * Ancient diwans: poems and abyat read page by page; poemsBeforeNew/abyatBeforeNew = poems found only
 * there and not in an earlier ancient diwan, so the corpus total counts each poem once.
 * Abyat = lines with hemistichs separated by "|"; words and letters are counted on the Arabic text.
 * When the Django API is online these come from GET /api/v1/corpus/ instead (see CorpusService).
 */
export const CORPUS_STATS: CorpusStats = {
  pages: 1455,
  diwans: [
    // the recent diwans (Daaray Kamil): 1-6 poems after the exile, 7 and 11 books
    { number: 1, title: 'ديوان القرآنية', latin: 'Dîwân al-Qour\'âniyya', abyat: 5588, hemistichs: 11203, words: 65700, letters: 266978, collection: '2007', kind: 'poems', poems: 261, poemsBefore: 0, poemsBeforeNew: 0, abyatBeforeNew: 0 },
    { number: 2, title: 'ديوان الأمداح النبوية', latin: 'Dîwân al-Amdâh an-Nabawiyya', abyat: 6059, hemistichs: 13156, words: 71121, letters: 287387, collection: '2007', kind: 'poems', poems: 167, poemsBefore: 0, poemsBeforeNew: 0, abyatBeforeNew: 0 },
    { number: 3, title: 'مراقي الأمن والسعادة', latin: 'Marâqî al-Amn wa-s-Sa\'âda', abyat: 3840, hemistichs: 7680, words: 44631, letters: 185764, collection: '2007', kind: 'poems', poems: 155, poemsBefore: 0, poemsBeforeNew: 0, abyatBeforeNew: 0 },
    { number: 4, title: 'الفيوضات الربانية بالأعوام والشهور', latin: 'Al-Fouyoudât ar-Rabbâniyya bil-A\'wâm wa-ch-Chouhoûr', abyat: 5523, hemistichs: 11046, words: 67682, letters: 278807, collection: '2007', kind: 'poems', poems: 341, poemsBefore: 0, poemsBeforeNew: 0, abyatBeforeNew: 0 },
    { number: 5, title: 'القصائد المطرزة بغير الآيات القرآنية', latin: 'Al-Qasâ\'id al-Moutarraza bi-Ghayr al-Âyât al-Qour\'âniyya', abyat: 5387, hemistichs: 10774, words: 69448, letters: 287667, collection: '2007', kind: 'poems', poems: 401, poemsBefore: 0, poemsBeforeNew: 0, abyatBeforeNew: 0 },
    { number: 6, title: 'الفيوضات الربانية في الذكر والشكر والتحدث بالنعم الإلهية', latin: 'Al-Fouyoudât ar-Rabbâniyya fî-z-Zikr wa-ch-Choukr wa-t-Tahaddous bin-Ni\'am al-Ilâhiyya', abyat: 4857, hemistichs: 9714, words: 57324, letters: 236171, collection: '2007', kind: 'poems', poems: 254, poemsBefore: 0, poemsBeforeNew: 0, abyatBeforeNew: 0 },
    { number: 7, title: 'المجموعة المشتملة على أجوبة ووصايا', latin: 'Al-Majmoû\'a al-Mouchtamila \'alâ Ajwiba wa Wasâyâ', abyat: 0, hemistichs: 0, words: 0, letters: 0, collection: '2007', kind: 'book', poems: 0, poemsBefore: 0, poemsBeforeNew: 0, abyatBeforeNew: 0 },
    { number: 11, title: 'المقدمة الكبرى في الصلاة على البشرى', latin: 'Al-Mouqaddima al-Koubrâ fî-s-Salâ \'alâ-l-Bouchrâ', abyat: 0, hemistichs: 0, words: 0, letters: 0, collection: '2007', kind: 'book', poems: 0, poemsBefore: 0, poemsBeforeNew: 0, abyatBeforeNew: 0 },
    // the ancient diwans (Serigne Abdoul Ahad, 1970s); figures read page by page, approximate until the manual review
    { number: 101, title: 'ديوان أبجد', latin: 'Dîwân Abjad', abyat: 1873, hemistichs: 3746, words: 0, letters: 0, collection: 'ancient', kind: 'poems', poems: 90, poemsBefore: 0, poemsBeforeNew: 0, abyatBeforeNew: 0 },
    { number: 102, title: 'مفتاح المنى والسؤل في الثناء على الله تعالى والرسول', latin: 'Miftâh al-Mounâ wa-s-Sou\'l', abyat: 2226, hemistichs: 4452, words: 0, letters: 0, collection: 'ancient', kind: 'poems', poems: 70, poemsBefore: 24, poemsBeforeNew: 22, abyatBeforeNew: 997 },
    { number: 103, title: 'سعادات المريدين في أمداح خير المرسلين', latin: 'Sa\'âdât al-Mourîdîn', abyat: 3512, hemistichs: 7024, words: 0, letters: 0, collection: 'ancient', kind: 'poems', poems: 148, poemsBefore: 20, poemsBeforeNew: 20, abyatBeforeNew: 851 },
    { number: 104, title: 'نور الدارين في خدمة الحامي عن العارين', latin: 'Noûr ad-Dârayn', abyat: 7560, hemistichs: 15120, words: 0, letters: 0, collection: 'ancient', kind: 'poems', poems: 410, poemsBefore: 18, poemsBeforeNew: 18, abyatBeforeNew: 327 },
    { number: 105, title: 'ديوان القصائد الخديمية المقيدة بالآيات القرآنية', latin: 'Al-Qasâ\'id al-Mouqayyada bil-Âyât al-Qour\'âniyya', abyat: 9458, hemistichs: 18916, words: 0, letters: 0, collection: 'ancient', kind: 'poems', poems: 431, poemsBefore: 64, poemsBeforeNew: 60, abyatBeforeNew: 1540 },
    { number: 106, title: 'ديوان الصلوات على النبي الهاشمي المنظومة والمنثورة', latin: 'Dîwân as-Salawât', abyat: 3908, hemistichs: 7816, words: 0, letters: 0, collection: 'ancient', kind: 'poems', poems: 38, poemsBefore: 20, poemsBeforeNew: 15, abyatBeforeNew: 1941 },
    { number: 107, title: 'ديوان مقدمة الخدمة في الصلاة على نبي الرحمة', latin: 'Dîwân Mouqaddimat al-Khidma fî-s-Salâ \'alâ Nabiyy ar-Rahma', abyat: 13, hemistichs: 26, words: 0, letters: 0, collection: 'ancient', kind: 'book', poems: 1, poemsBefore: 1, poemsBeforeNew: 1, abyatBeforeNew: 13 },
    { number: 108, title: 'ديوان مطلب الفوزين', latin: 'Dîwân Matlab al-Fawzayn', abyat: 3369, hemistichs: 6738, words: 0, letters: 0, collection: 'ancient', kind: 'poems', poems: 82, poemsBefore: 52, poemsBeforeNew: 42, abyatBeforeNew: 2490 },
    { number: 109, title: 'الفلك المشحون', latin: 'Al-Foulk al-Mach\'hoûn', abyat: 8994, hemistichs: 17988, words: 85164, letters: 341688, collection: 'ancient', kind: 'poems', poems: 151, poemsBefore: 0, poemsBeforeNew: 0, abyatBeforeNew: 0 },
    { number: 110, title: 'ديوان بغير الآيات القرآنية', latin: 'Dîwân bi-Ghayr al-Âyât al-Qour\'âniyya', abyat: 10553, hemistichs: 21106, words: 0, letters: 0, collection: 'ancient', kind: 'poems', poems: 683, poemsBefore: 56, poemsBeforeNew: 18, abyatBeforeNew: 272 },
    { number: 111, title: 'ديوان ٣١٣', latin: 'Dîwân 313', abyat: 9680, hemistichs: 19360, words: 0, letters: 0, collection: 'ancient', kind: 'poems', poems: 480, poemsBefore: 4, poemsBeforeNew: 3, abyatBeforeNew: 26 },
    { number: 112, title: 'الحكم الخديمية', latin: 'Al-Hikam al-Khadîmiyya', abyat: 0, hemistichs: 0, words: 0, letters: 0, collection: 'ancient', kind: 'book', poems: 0, poemsBefore: 0, poemsBeforeNew: 0, abyatBeforeNew: 0 },
    { number: 113, title: 'سلك الجواهر', latin: 'Silk al-Jawâhir', abyat: 0, hemistichs: 0, words: 0, letters: 0, collection: 'ancient', kind: 'book', poems: 0, poemsBefore: 0, poemsBeforeNew: 0, abyatBeforeNew: 0 },
    { number: 114, title: 'ديوان العلوم الدينية', latin: 'Dîwân al-\'Ouloûm ad-Dîniyya', abyat: 0, hemistichs: 0, words: 0, letters: 0, collection: 'ancient', kind: 'book', poems: 0, poemsBefore: 0, poemsBeforeNew: 0, abyatBeforeNew: 0 },
  ],
};

/** First bayt of D01K08, with its tashkeel and its local transcription, as produced by the backend. */
export const FEATURED_BAYT: Bayt & { poemName: string; diwan: number } = {
  poemName: 'أَعُوذُ بِاللَّهِ مِنَ الشَّيْطَانِ الرَّجِيمِ وَقَدْ أَعَاذَنِي مِنْهُ',
  diwan: 1,
  hemistichs: ['إِلَيَّ وَحْدِي سَلَبَ الْقُرْآنَا', 'مَنْ كَوْنُهُ لِي بِالْمُنَى قَدْ آنَا'],
  transcription: ["ilayya wahdî salabal qour'ânâ", 'man kawnouhou lî bil mounâ qad ânâ'],
};
