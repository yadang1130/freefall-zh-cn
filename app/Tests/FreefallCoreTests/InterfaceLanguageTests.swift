import Foundation
import Testing
@testable import FreefallCore

@Test func localizedSlotsDoNotInterpretSubstitutedData() {
    #expect(InterfaceLanguage.format("{1} → {0} / {1}", arguments: ["A {1} %s", "B {0}"]) == "B {0} → A {1} %s / B {0}")
    #expect(InterfaceLanguage.format("{{0}} {9} {x}", arguments: ["值"]) == "{值} {9} {x}")
    #expect(ffText("Untranslated {0}", 42) == "Untranslated 42")
}

@Test func languagePacksHaveMatchingKeysAndPreserveIdentities() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Localization")
    func table(_ language: String, _ name: String) throws -> [String: String] {
        let data = try Data(contentsOf: root.appendingPathComponent(language + ".lproj/" + name + ".strings"))
        return try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String])
    }
    for name in ["InfoPlist", "Interface"] {
        let english = try table("en", name)
        let chinese = try table("zh-Hans", name)
        #expect(english.keys == chinese.keys)
        #expect(!chinese.values.contains(""))
        if name == "Interface" {
            #expect(chinese["Allow Drive mode"] == "允许接管模式")
            #expect(chinese["Settings"] == "设置")
            #expect(english.allSatisfy { $0.key == $0.value })
        }
    }
    #expect(InputMode.background.rawValue == "background")
    #expect(BrainLaunch.provider(named: "Demo").vendor == "fake")
    #expect(Disclosure.recipient(spec: "deepseek:any") == "DeepSeek")
}
