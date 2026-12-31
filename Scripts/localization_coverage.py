"""Offline requirements shared by the app target and the store export audit."""

import json
import re
import unicodedata
from urllib.parse import urlsplit

# Apple publishes the store language set independently from Xcode's knownRegions.
# https://developer.apple.com/help/app-store-connect/reference/app-information/app-store-localizations/
STORE = dict(pair.split(":") for pair in """
ar-SA:ar bn-BD:bn ca:ca cs:cs da:da de-DE:de el:el en-AU:en-AU en-CA:en-CA
en-GB:en-GB en-US:en es-ES:es es-MX:es-MX fi:fi fr-CA:fr-CA fr-FR:fr gu-IN:gu
he:he hi:hi hr:hr hu:hu id:id it:it ja:ja kn-IN:kn ko:ko ml-IN:ml mr-IN:mr
ms:ms nl-NL:nl no:nb or-IN:or pa-IN:pa pl:pl pt-BR:pt-BR pt-PT:pt-PT ro:ro ru:ru
sk:sk sl-SI:sl sv:sv ta-IN:ta te-IN:te th:th tr:tr uk:uk ur-PK:ur vi:vi
zh-Hans:zh-Hans zh-Hant:zh-Hant
""".split())
EXTRA = set("bg en-IE en-IN en-NZ en-SG en-ZA es-419 es-US kk lt zh-Hant-HK".split())
APP = set(STORE.values()) | EXTRA
PLATFORMS = {"iOS", "macOS", "visionOS"}
PROMPTS = {"NSCameraUsageDescription", "NSPhotoLibraryAddUsageDescription",
           "NSPhotoLibraryUsageDescription", "NSSpeechRecognitionUsageDescription"}
LIMITS = {"name": 30, "subtitle": 30, "description": 4000, "promotionalText": 170}
URLS = {"marketingURL", "supportURL", "privacyPolicyURL"}
CAPTIONS = {"welcome", "studio", "detail", "gallery"}
DEBRIS = re.compile(r"(?:⁇|KCharselect|star name|Constellation name|\. kgm|YEMITI HUYE|"
                    r"Sljedeći članak|Reportable status|(?<=[^\x00-\x7F])(?:Name|NAME)$|"
                    r"(.{4,45})\1\1|\b(\w{3,})\s+\2\s+\2\b)", re.I)
WRITING_SYSTEMS = {
    "ar": "ARABIC", "bg": "CYRILLIC", "bn": "BENGALI", "el": "GREEK", "gu": "GUJARATI",
    "he": "HEBREW", "hi": "DEVANAGARI", "ja": "CJK HIRAGANA KATAKANA KATAKANA-HIRAGANA", "kk": "CYRILLIC",
    "kn": "KANNADA", "ko": "HANGUL", "ml": "MALAYALAM", "mr": "DEVANAGARI", "or": "ORIYA",
    "pa": "GURMUKHI", "ru": "CYRILLIC", "ta": "TAMIL", "te": "TELUGU", "th": "THAI",
    "uk": "CYRILLIC", "ur": "ARABIC", "zh": "CJK",
}


def unique(pairs):
    obj = {}
    for k, value in pairs:
        if k in obj:
            raise ValueError(f"Duplicate field: {k}")
        obj[k] = value
    return obj


def read(path):
    return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique)


def exact(actual, required, context):
    actual, required = set(actual), set(required)
    if actual != required:
        raise ValueError(f"{context}: missing {sorted(required - actual)}, unexpected {sorted(actual - required)}")


def check_text(region, value, context):
    if not isinstance(value, str) or not value.strip() or value != value.strip():
        raise ValueError(f"{context}: blank or padded text")
    if DEBRIS.search(value) or re.search(r"[\x00-\x09\x0b-\x1f\x7f-\x9f\ufffd]", value):
        raise ValueError(f"{context}: corrupted or repeated text")
    expected = WRITING_SYSTEMS.get(region.split("-")[0], "").split()
    allowed = set(expected) | {"LATIN", "MODIFIER", "IDEOGRAPHIC"}
    depth = 0
    for char in value:
        if char in "\u2066\u2067\u2068":
            depth += 1
        if char == "\u2069":
            depth -= 1
        if depth < 0:
            break
        if char.isalpha() and not char.isascii():
            script = unicodedata.name(char, "").split(" ")[0]
            if script not in allowed:
                raise ValueError(f"{context}: unexpected {script} character {char!r}")
    if depth != 0:
        raise ValueError(f"{context}: unbalanced directional isolates")


def normalized(text):
    return "".join(c for c in unicodedata.normalize("NFKC", text).casefold()
                   if unicodedata.category(c) != "Cf")


def exclusions(root):
    terms = read(root / "Localization/ExcludedTerms.json")
    for lang in {l.split("-")[0] for l in APP}:
        if not terms.get(lang):
            raise ValueError(f"Missing exclusions for {lang}")
    return {normalized(t) for words in terms.values() for t in words} | {"settings", "preferences"}


def check_store(root):
    banned = exclusions(root)
    data = read(root / "Localization/AppStore.json")
    exact(data, {"platforms", "localizations"}, "Store catalog")
    exact(data["platforms"], PLATFORMS, "Store platforms")
    entries = data["localizations"]
    exact(entries, STORE, "Store locales")
    for code, m in entries.items():
        exact(m, set(LIMITS) | URLS | {"keywords", "captions"}, code)
        exact(m["captions"], CAPTIONS, f"{code} captions")
        for k, v in {**m, **m["captions"]}.items():
            if k == "captions":
                continue
            check_text(STORE[code], v, f"{code}/{k}")
            folded = normalized(v)
            if any(term in folded for term in banned):
                raise ValueError(f"{code}/{k}: excluded marketing term")
            if k in URLS:
                url = urlsplit(v)
                if url.scheme != "https" or not url.hostname:
                    raise ValueError(f"{code}/{k}: invalid URL")
            elif k == "keywords":
                parts = v.casefold().split(",")
                if (len(v.encode("utf-8")) > 100 or len(set(parts)) != len(parts)
                        or any(len(p) < 3 or p != p.strip() for p in parts)):
                    raise ValueError(f"{code}: invalid keyword length, spacing or duplication")
            elif len(v) > LIMITS.get(k, 35) or (k == "name" and len(v) < 2):
                raise ValueError(f"{code}/{k}: length out of range")
            if k in {"description", "subtitle", "promotionalText"} and not code.startswith("en-"):
                if v == entries["en-US"][k]:
                    raise ValueError(f"{code}/{k}: untranslated English text")
    return entries


def title_tag(region):
    # These catalogs share base-language titles except for Portuguese and Chinese.
    if region.startswith("pt-"):
        return region
    if region.startswith("zh-"):
        return "-".join(region.split("-")[:2])
    return region.split("-")[0]


def check_examples(root):
    required = {title_tag(l) for l in APP} - {"en"}
    count = 0
    for path in [root / "GlyphCanvas/StarterPrints/StarterPrints.json", root / "Website/examples/manifest.json"]:
        data = read(path)
        ids = set()
        if not data["examples"] or data["version"] != 1:
            raise ValueError(f"{path}: empty or unsupported example catalog")
        for example in data["examples"]:
            name = example["id"]
            if not name or name in ids:
                raise ValueError(f"{path}: invalid or duplicate ID {name!r}")
            ids.add(name)
            titles = example["localizedTitles"]
            for lang in required | {"en"}:
                title = example["title"] if lang == "en" else titles.get(lang)
                check_text(lang, title, f"{path.name}/{name}/{lang}")
                if len(title) > 120:
                    raise ValueError(f"{path.name}/{name}/{lang}: title too long")
        if path.name == "manifest.json":
            if path.stat().st_size > 512 * 1024:
                raise ValueError("Remote catalog exceeds the app download limit")
            featured = data["featuredExamples"]
            for lang in APP | set(STORE) | {"default"}:
                if featured.get(lang) not in ids:
                    raise ValueError(f"Missing or invalid featured example for {lang}")
        count += len(ids)
    return count
