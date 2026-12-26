enum Lang: String, CaseIterable, Identifiable {
    case ar, dz, kab, fr, en
    var id: String { rawValue }
    var index: Int { Lang.allCases.firstIndex(of: self)! }
    var name: String { ["العربية", "الدارجة", "Taqbaylit", "Français", "English"][index] }
    var rtl: Bool { self == .ar || self == .dz }
}
enum K: Int { case home, library, settings, add, empty, search, effects, color, follow, language }
func tr(_ k: K, _ l: Lang) -> String {
    let table = [
        "الرئيسية|المكتبة|الإعدادات|أضف موسيقاك|لا توجد أغانٍ بعد|ابحث|التأثيرات|اللون|يتبع لون الغلاف|اللغة",
        "الرئيسية|المكتبة|الريڨلاج|زيد الموسيقى تاعك|ما كاين حتى غنية درك|حوّس|الإيفي|اللون|يتبع لون التصويرة|اللغة",
        "Agejdan|Tamkarḍit|Iɣewwaren|Rnu aẓawan-ik|Ulac tizlatin akka tura|Nadi|Isemdayen|Ini|Ddu d yini n tugna|Tutlayt",
        "Accueil|Bibliothèque|Réglages|Ajouter de la musique|Aucun titre pour l’instant|Rechercher|Effets|Couleur|Suivre la pochette|Langue",
        "Home|Library|Settings|Add your music|No songs yet|Search|Effects|Color|Follow artwork|Language"
    ]
    return table[l.index].split(separator: "|").map(String.init)[k.rawValue]
}
