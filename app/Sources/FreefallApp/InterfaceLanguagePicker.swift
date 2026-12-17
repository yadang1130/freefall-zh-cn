import FreefallCore
import SwiftUI

/// Interface language and speech recognition are independent. Apply a change
/// only on relaunch, never interrupt a task or accept a pending action.
struct InterfaceLanguagePicker: View {
    var compact = false
    @AppStorage(InterfaceLanguage.preference) private var language = InterfaceLanguage.current
    @ViewState private var busy = false

    var body: some View {
        HStack {
            Picker(ffText("Interface language"), selection: $language) {
                Text(verbatim: "简体中文").tag(InterfaceLanguage.chinese)
                Text(verbatim: "English").tag(InterfaceLanguage.english)
            }
            .pickerStyle(.menu)
            .labelStyle(.titleOnly)
            .fixedSize()
            if language != InterfaceLanguage.current {
                Button(ffText("Restart to apply")) {
                    guard let updates = (NSApp.delegate as? AppDelegate)?.updates else { return }
                    guard !updates.taskRunning else { busy = true; return }
                    updates.relaunch()
                }
                .help(ffText("Restart Freefall to apply the new language."))
                .alert(ffText("Finish the current task before restarting."), isPresented: $busy) {
                    Button(ffText("OK"), role: .cancel) {}
                }
            }
        }
        .controlSize(compact ? .small : .regular)
    }
}
