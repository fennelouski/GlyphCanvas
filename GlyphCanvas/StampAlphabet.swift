// A curated set of standalone glyphs for each supported writing system.
import Foundation

struct StampAlphabet {
    let letters: String
    let digits: String
    let punctuation: String

    private static let latin = "abcdefghijklmnopqrstuvwxyz"
    private static let defaultDigits = "0123456789"
    private static let defaultPunctuation = ".,:;!?@#&()"

    private init(
        _ letters: String,
        digits: String = Self.defaultDigits,
        punctuation: String = Self.defaultPunctuation
    ) {
        self.letters = letters
        self.digits = digits
        self.punctuation = punctuation
    }

    /// Use the app's selected language, which can differ from the device's region.
    static let current = forLanguage(Bundle.main.preferredLocalizations.first ?? "en")

    static func forLanguage(_ identifier: String) -> Self {
        let language = Locale.Language(identifier: identifier)
        let region = language.region?.identifier ?? ""
        return switch language.languageCode?.identifier {
        case "ar": Self("ابتثجحخدذرزسشصضطظعغفقكلمنهويءآأؤإئىة", digits: "٠١٢٣٤٥٦٧٨٩", punctuation: "،؛؟.!@#&()")
        case "bg": Self("абвгдежзийклмнопрстуфхцчшщъьюя")
        case "bn": Self("অআইঈউঊঋএঐওঔকখগঘঙচছজঝঞটঠডঢণতথদধনপফবভমযরলশষসহড়ঢ়য়ৎ", digits: "০১২৩৪৫৬৭৮৯", punctuation: "।.,;:!?")
        case "ca": Self(latin + "àçèéíïòóúü", punctuation: ".,:;!?·«»@#&()")
        case "cs": Self("aábcčdďeéěfghiíjklmnňoópqrřsštťuúůvwxyýzž")
        case "da": Self(latin + "æøå")
        case "de": Self(latin + "äöüß")
        case "el": Self("αβγδεζηθικλμνξοπρσςτυφχψωάέήίόύώϊϋΐΰ", punctuation: ".,:;!?·«»@#&()")
        case "es": Self("abcdefghijklmnñopqrstuvwxyzáéíóúü", punctuation: ".,:;¡!¿?@#&()")
        case "fi": Self(latin + "åäöšž")
        case "fr": Self(latin + "àâæçéèêëîïôœùûüÿ", punctuation: ".,:;!?«»@#&()")
        case "gu": Self("અઆઇઈઉઊઋએઐઓઔકખગઘઙચછજઝઞટઠડઢણતથદધનપફબભમયરલવશષસહળ", digits: "૦૧૨૩૪૫૬૭૮૯")
        case "he": Self("אבגדהוזחטיכךלמםנןסעפףצץקרשת", punctuation: ".,:;!?־׳״@#&()")
        case "hi": Self("अआइईउऊऋएऐओऔकखगघङचछजझञटठडढणतथदधनपफबभमयरलवशषसहक़ख़ग़ज़ड़ढ़फ़", digits: "०१२३४५६७८९", punctuation: "।॥.,;:!?")
        case "hr": Self("abcčćdđefghijklmnoprsštuvzž")
        case "hu": Self("aábcdeéfghiíjklmnoóöőpqrstuúüűvwxyz")
        case "id": Self(latin + "é")
        case "it": Self("abcdefghilmnopqrstuvzàèéìíîòóùú")
        case "ja": Self(
            "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをん" +
            "アイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワヲン" +
            "がぎぐげござじずぜぞだぢづでどばびぶべぼぱぴぷぺぽ日本文字写真光影空海森山雨雪花",
            punctuation: "。、・「」！？ー"
        )
        case "kk": Self("аәбвгғдеёжзийкқлмнңоөпрстуұүфхһцчшщъыіьэюя")
        case "kn": Self("ಅಆಇಈಉಊಋಎಏಐಒಓಔಕಖಗಘಙಚಛಜಝಞಟಠಡಢಣತಥದಧನಪಫಬಭಮಯರಲವಶಷಸಹಳ", digits: "೦೧೨೩೪೫೬೭೮೯")
        case "ko": Self(
            "ㄱㄴㄷㄹㅁㅂㅅㅇㅈㅊㅋㅌㅍㅎㄲㄸㅃㅆㅉㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ" +
            "가나다라마바사아자차카타파하한글사진빛그림",
            punctuation: ".,:;!?·「」@#&()"
        )
        case "lt": Self("aąbcčdeęėfghiįyjklmnoprsštuųūvzž")
        case "ml": Self("അആഇഈഉഊഋഎഏഐഒഓഔകഖഗഘങചഛജഝഞടഠഡഢണതഥദധനപഫബഭമയരലവശഷസഹളഴറൺൻർൽൾ", digits: "൦൧൨൩൪൫൬൭൮൯")
        case "mr": Self("अआइईउऊऋएऐओऔअंअःॲऑकखगघङचछजझञटठडढणतथदधनपफबभमयरलवशषसहळक्षज्ञ", digits: "०१२३४५६७८९", punctuation: "।॥.,;:!?")
        case "ms": Self(latin)
        case "nb", "no": Self(latin + "æøå")
        case "nl": Self(latin + "áéëïóöü")
        case "or": Self("ଅଆଇଈଉଊଋଏଐଓଔକଖଗଘଙଚଛଜଝଞଟଠଡଢଣତଥଦଧନପଫବଭମଯରଲଳଵଶଷସହଡ଼ଢ଼ୟ", digits: "୦୧୨୩୪୫୬୭୮୯", punctuation: "।.,;:!?")
        case "pa": Self("ਅਆਇਈਉਊਏਐਓਔਸਹਕਖਗਘਙਚਛਜਝਞਟਠਡਢਣਤਥਦਧਨਪਫਬਭਮਯਰਲਵੜਸ਼ਖ਼ਗ਼ਜ਼ਫ਼ਲ਼", digits: "੦੧੨੩੪੫੬੭੮੯", punctuation: "।॥.,;:!?")
        case "pl": Self("aąbcćdeęfghijklłmnńoópqrsśtuvwxyzźż")
        case "pt": Self(latin + "áàâãçéêíóôõú")
        case "ro": Self("aăâbcdefghiîjklmnopqrsștțuvwxyz")
        case "ru": Self("абвгдеёжзийклмнопрстуфхцчшщъыьэюя")
        case "sk": Self("aáäbcčdďeéfghiíjklĺľmnňoóôpqrŕsštťuúvwxyýzž")
        case "sl": Self("abcčdefghijklmnoprsštuvzž")
        case "sv": Self(latin + "åäöé")
        case "ta": Self("அஆஇஈஉஊஎஏஐஒஓஔஃக்ங்ச்ஞ்ட்ண்த்ந்ப்ம்ய்ர்ல்வ்ழ்ள்ற்ன்ஜ்ஷ்ஸ்ஹ்", digits: "௦௧௨௩௪௫௬௭௮௯")
        case "te": Self("అఆఇఈఉఊఋఎఏఐఒఓఔకఖగఘఙచఛజఝఞటఠడఢణతథదధనపఫబభమయరలవశషసహళఱ", digits: "౦౧౨౩౪౫౬౭౮౯")
        case "th": Self("กขฃคฅฆงจฉชซฌญฎฏฐฑฒณดตถทธนบปผฝพฟภมยรลวศษสหฬอฮะาำเแโใไฤฦ", digits: "๐๑๒๓๔๕๖๗๘๙", punctuation: "ๆฯ.,:;!?")
        case "tr": Self("abcçdefgğhıijklmnoöprsştuüvyz")
        case "uk": Self("абвгґдеєжзиіїйклмнопрстуфхцчшщьюя", punctuation: ".,:;!?ʼ@#&()")
        case "ur": Self("اآبپتٹثجچحخدڈذرڑزژسشصضطظعغفقکگلمنںوہھءئیے", digits: "۰۱۲۳۴۵۶۷۸۹", punctuation: "،؛؟۔!@#&()")
        case "vi": Self("aàáảãạăằắẳẵặâầấẩẫậbcdđeèéẻẽẹêềếểễệghiìíỉĩịklmnoòóỏõọôồốổỗộơờớởỡợpqrstuùúủũụưừứửữựvxyỳýỷỹỵ")
        case "zh" where language.script?.identifier == "Hant" || ["HK", "TW", "MO"].contains(region):
            if region == "HK" {
                Self("的一是在有我人這中大來上個國到說們為子學時年會看見開關門東車書寫畫顏圖藝體愛雲風龍馬魚鳥飛萬與樂氣光影字形香港粵廣嘅喺咗嚟佢哋", punctuation: "，。！？、；：「」")
            } else {
                Self("的一是在有我人這中大來上個國到說們為子學時年會看見開關門東車書寫畫顏圖藝體愛雲風龍馬魚鳥飛萬與樂氣光影字形臺灣顆點線轉", punctuation: "，。！？、；：「」")
            }
        case "zh":
            Self("的一是在有我人这中大来上个国到说们为子学时年会看见开关门东车书写画颜图艺体爱云风龙马鱼鸟飞万与乐气光影字形山水天地花雨雪", punctuation: "，。！？、；：“”")
        default: Self(latin)
        }
    }

    func letterPresets(locale: Locale) -> (uppercase: String, lowercase: String, uncased: String) {
        var uppercase = ""
        var lowercase = ""
        var uncased = ""
        var seen = Set<Character>()
        for letter in letters where seen.insert(letter).inserted {
            if letter.isCased {
                let lower = String(letter)
                // A stamp is a single grapheme. Unicode's default uppercase for ß is two letters.
                let upper = letter == "ß" ? "ẞ" : lower.uppercased(with: locale)
                PredefinedStampSets.mergeAppendingUnique(into: &uppercase, preset: upper)
                PredefinedStampSets.mergeAppendingUnique(into: &lowercase, preset: lower)
            } else {
                uncased.append(letter)
            }
        }
        return (uppercase, lowercase, uncased)
    }

    static let currentLocale = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")
}
