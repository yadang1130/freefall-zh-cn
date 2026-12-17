import FreefallClient
import FreefallCore
import SwiftUI

/// Step 3, Voice: the talk shortcut, then speech to text. The on-device
/// models are the installer from Settings > Voice (`SpeechModels`): size,
/// installed state, the recommended default, download progress and Cancel.
/// Nothing downloads until the user picks a model, and nothing is bundled in
/// the DMG; every file is checked against its SHA-256 by the brain before it
/// counts. Continuing with no model is fine: speech then goes to the cloud,
/// or the user types instead.
extension OnboardingView {
    @ViewBuilder var voiceStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Text(ffText("Hold")).font(.system(.title3, weight: .semibold)).foregroundStyle(OB.ink)
                if state.companion.talk == .defaultTalk {
                    OBKeycap(text: "⌃ control")
                    Text("+").font(.title3).foregroundStyle(OB.ink2)
                    OBKeycap(text: "space")
                } else {
                    OBKeycap(text: state.companion.talk.display)
                }
                Text(ffText("to talk, in any app.")).font(.system(.title3, weight: .semibold)).foregroundStyle(OB.ink)
            }
            .accessibilityElement(children: .ignore)
            .obLabel(ffText("Hold {0} to talk, in any app. Change it in Settings > Shortcuts.", state.companion.talk.words))

            speechModelList

            OBSwitch(title: ffText("Also speak replies"), detail: ffText("Off by default. Answers are always written on screen; this reads them out loud too."),
                     isOn: $state.voiceOn, hint: ffText("Turns spoken replies on or off. Answers stay written on screen either way."))
            if state.voiceOn {
                HStack(spacing: 12) {
                    OBSegments(label: ffText("Reply voice"), options: [(SpeechSettings.Engine.system, ffText("On this Mac")), (.openai, "OpenAI")],
                               selection: Binding(get: { state.voiceEngine }, set: { e in
                                   state.voiceEngine = e
                                   state.voiceName = ""
                               }))
                    Button { state.playTestReply() } label: {
                        Label(ffText("Play a test reply"), systemImage: "speaker.wave.2.fill").labelStyle(.titleAndIcon)
                    }
                    .buttonStyle(OBSecondaryButton())
                    .obControl(ffText("Play a test reply"), hint: ffText("Speaks one sample line in the chosen voice. No microphone needed."))
                }
                Text(voiceNote).font(.callout).foregroundStyle(OB.ink2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear { if !isStatic { speech.refresh() } }
    }

    var voiceNote: String {
        if state.voiceEngine == .system { return ffText("Spoken on this Mac. Nothing leaves it.") }
        return state.keyIsSaved("OPENAI_API_KEY")
            ? ffText("Each reply's text goes to OpenAI.") : ffText("Needs an OpenAI key. Until then it speaks on this Mac.")
    }

    // MARK: Speech to text

    @ViewBuilder var speechModelList: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(ffText("Speech to text")).font(.system(.headline)).foregroundStyle(OB.ink)
                .obLabel(ffText("Speech to text")).accessibilityAddTraits(.isHeader)
            if !speech.available {
                Text(ffText("On-device speech needs Python 3.12 or 3.13 in this brain. You can still use the cloud, or set it up later in Settings > Voice."))
                    .font(.callout).foregroundStyle(OB.ink2).fixedSize(horizontal: false, vertical: true)
            } else if speech.needsRuntime {
                Text(ffText("On-device speech is not part of this brain. Freefall.dmg includes it. You can still use the cloud."))
                    .font(.callout).foregroundStyle(OB.ink2).fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 0) {
                ForEach(Array(LocalSpeechModel.all.enumerated()), id: \.element.id) { i, m in
                    if i > 0 { Rectangle().fill(OB.line).frame(height: 1).padding(.leading, 14) }
                    speechRow(m)
                }
                Rectangle().fill(OB.line).frame(height: 1).padding(.leading, 14)
                cloudRow
            }
            .background(RoundedRectangle(cornerRadius: 14).fill(OB.card))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(OB.line, lineWidth: 1))
            Text(speechNote).font(.callout).foregroundStyle(OB.ink2).fixedSize(horizontal: false, vertical: true)
        }
    }

    var speechNote: String {
        state.speechModel.isEmpty
            ? ffText("Nothing downloads until you pick a model. You can continue without one and pick it later in Settings > Voice.")
            : ffText("Your voice stays on this Mac, so Live mode stays off. The text of what you say still goes to your model.")
    }

    func speechRow(_ m: LocalSpeechModel) -> some View {
        let s = speech.state(m.id)
        let inUse = state.speechModel == m.id && s == .ready
        return HStack(spacing: 12) {
            Image(systemName: inUse ? "checkmark.circle.fill" : "waveform")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(inUse ? OB.accentText : OB.ink2)
                .frame(width: 22).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(m.name).font(.system(.body, weight: .semibold)).foregroundStyle(OB.ink)
                    Text((InterfaceLanguage.isChinese ? m.id == "whisper:small" : m.isDefault) ? ffText("Recommended · {0}", m.size) : m.size).font(.callout).foregroundStyle(OB.ink2)
                }
                if case .downloading(let p) = s {
                    HStack(spacing: 8) {
                        OBProgressBar(value: p).frame(width: 180)
                        Text(ffText("Downloading {0}%", Int(p * 100))).font(.callout.monospacedDigit()).foregroundStyle(OB.ink2)
                    }
                } else if case .failed(let why) = s {
                    Text(why).font(.callout).foregroundStyle(OB.ink).fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(m.note).font(.callout).foregroundStyle(OB.ink2).lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            speechAction(m, s, inUse: inUse)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder func speechAction(_ m: LocalSpeechModel, _ s: SpeechModelState, inUse: Bool) -> some View {
        switch s {
        case .checking, .unavailable:
            if speech.available && !speech.needsRuntime && !isStatic { ProgressView().controlSize(.small) }
        case .missing, .failed:
            Button(s == .missing ? ffText("Download") : ffText("Try again")) { download(m) }
                .buttonStyle(OBSecondaryButton())
                .disabled(speech.working != nil || speech.needsRuntime || !speech.available)
                .obControl(ffText("Download {0}", m.name), hint: ffText("Downloads {0} once from Hugging Face, checks every file, then keeps your voice on this Mac", m.size))
        case .downloading:
            Button(ffText("Cancel")) { speech.cancel() }
                .buttonStyle(OBSecondaryButton())
                .obControl(ffText("Cancel download"), hint: ffText("Stops the {0} download. Nothing half-downloaded is kept.", m.name))
        case .ready:
            if inUse {
                OBStatusTag(on: true, onText: ffText("In use")).obLabel(ffText("{0}: in use", m.name))
            } else {
                Button(ffText("Use")) { state.speechModel = m.id }
                    .buttonStyle(OBSecondaryButton())
                    .obControl(ffText("Use {0}", m.name), hint: ffText("Already on this Mac. Turns your speech into text here."))
            }
        }
    }

    func download(_ m: LocalSpeechModel) {
        speech.install(m.id) { [state] in state.speechModel = m.id }
    }

    var cloudRow: some View {
        let on = state.speechModel.isEmpty
        return HStack(spacing: 12) {
            Image(systemName: on ? "checkmark.circle.fill" : "cloud")
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(on ? OB.accentText : OB.ink2)
                .frame(width: 22).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(ffText("Cloud")).font(.system(.body, weight: .semibold)).foregroundStyle(OB.ink)
                Text(ffText("No download. Your voice goes with your request, to the companies you agreed to."))
                    .font(.callout).foregroundStyle(OB.ink2).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            if on {
                OBStatusTag(on: true, onText: ffText("In use")).obLabel(ffText("Cloud speech to text: in use"))
            } else {
                Button(ffText("Use")) { state.speechModel = "" }
                    .buttonStyle(OBSecondaryButton())
                    .obControl(ffText("Use cloud speech to text"), hint: ffText("Sends your voice with your request instead of keeping it on this Mac"))
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
    }
}

/// A thin progress bar drawn in SwiftUI (so it also renders to PNG).
struct OBProgressBar: View {
    let value: Double
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(OB.line)
                Capsule().fill(OB.action).frame(width: g.size.width * min(1, max(0, value)))
            }
        }
        .frame(height: 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ffText("Download progress"))
        .accessibilityValue(ffText("{0} percent", Int(value * 100)))
    }
}
