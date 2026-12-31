# GlyphCanvas localization

The app target shares one set of resources across iPhone, iPad, Mac and Vision Pro. The 50 keys in `AppStore.json` are [App Store Connect locales](https://developer.apple.com/help/app-store-connect/reference/app-information/app-store-localizations/). Each entry supplies the same product information to iOS, macOS and visionOS. The four captions describe the existing creative scenes. This catalog does not cause a submission or a network request.

`Scripts/localization_coverage.py` records each store code’s app language independently of Xcode. For example, Norwegian maps to `nb`. Eleven additional app variants have no separate store listing. The app uses English base titles, region-specific Portuguese titles, script-specific Chinese titles and shared language titles elsewhere. All 104 examples are checked against these rules.

## Updating translations

Reuse reviewed translations before writing new text. Edit the local strings and JSON files directly. Keep all four purpose prompts consistent with the actions the app actually performs. Use formatted duration strings when a localized number needs a unit. Check the [name and subtitle limits](https://developer.apple.com/help/app-store-connect/reference/app-information/app-information/) and [platform field limits](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/). The project limits scene captions to 35 characters. The keyword field uses a 100-byte UTF-8 budget.

## Running the checks

From the repository root, run the following commands.

```sh
/usr/bin/python3 -EsB Scripts/localization_audit.py
/usr/bin/python3 -EsB Scripts/test_localization_audit.py
```

The app target runs the first command before compilation. A missing required language, missing key, broken placeholder, unbalanced directional isolate, invalid catalog entry or excluded marketing term fails the check. The audit reads prepared files only. Keep the store catalog, exclusion list and example manifest in any sparse checkout used for builds.

After compiling, run `Scripts/localization_audit.py --derived-data` with the directories containing the three platforms’ Swift extraction files. Each supplied directory must contain application strings. This additional step detects new source keys missing from English.

Before publishing, inspect the actual localized captures at full resolution, including small text inside the app. Check right-to-left presentation, text enlargement and long translations in the current build. The automated checks cannot establish visual fit or idiomatic quality.
