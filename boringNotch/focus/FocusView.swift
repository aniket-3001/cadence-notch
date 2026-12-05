//
//  FocusView.swift
//  The "Focus" tab shown inside the open notch.
//
//  Styled after Apple's own apps: SF Rounded numerals, SF Symbols, soft glass-like capsules
//  and a gradient progress ring. Everything fits in the notch's fixed height.
//

import SwiftUI

struct FocusView: View {
    @ObservedObject private var focus = FocusManager.shared

    var body: some View {
        HStack(spacing: 24) {
            timerRing
            VStack(alignment: .leading, spacing: 11) {
                header
                controls
                soundRow
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 6)
        .animation(.smooth(duration: 0.3), value: focus.phase)
        .animation(.smooth(duration: 0.3), value: focus.runState)
    }

    // MARK: Colours

    private var tint: Color {
        focus.phase.isBreak ? Color(red: 0.30, green: 0.85, blue: 0.62) : Color(red: 1.0, green: 0.60, blue: 0.20)
    }

    private var tintGradient: LinearGradient {
        let colors: [Color] = focus.phase.isBreak
            ? [Color(red: 0.42, green: 0.92, blue: 0.72), Color(red: 0.20, green: 0.74, blue: 0.62)]
            : [Color(red: 1.0, green: 0.72, blue: 0.28), Color(red: 1.0, green: 0.45, blue: 0.22)]
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    // MARK: Timer ring

    private var timerRing: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.09), lineWidth: 8)
            // Nothing is drawn until the timer has moved, so no stray dot shows at the start.
            if focus.progress > 0.004 {
            Circle()
                .trim(from: 0, to: focus.progress)
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: focus.phase.isBreak
                            ? [Color(red: 0.20, green: 0.74, blue: 0.62), Color(red: 0.42, green: 0.92, blue: 0.72)]
                            : [Color(red: 1.0, green: 0.45, blue: 0.22), Color(red: 1.0, green: 0.74, blue: 0.30)]),
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 8, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: tint.opacity(0.35), radius: 6)
                .animation(.linear(duration: 0.25), value: focus.progress)
            }
            VStack(spacing: 3) {
                Text(timeString)
                    .font(.system(size: 31, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .contentTransition(.numericText(countsDown: true))
                    .animation(.snappy, value: focus.remainingSeconds)
                Text(focus.phase.title.uppercased())
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(1.4)
                    .foregroundStyle(tint)
            }
        }
        .frame(width: 124, height: 124)
        .padding(4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(focus.phase.title) timer")
        .accessibilityValue("\(timeString) remaining")
    }

    private var timeString: String {
        String(format: "%02d:%02d", focus.remainingSeconds / 60, focus.remainingSeconds % 60)
    }

    // MARK: Header (rounds + today)

    private var header: some View {
        HStack(spacing: 10) {
            HStack(spacing: 5) {
                ForEach(0..<focus.preset.roundsBeforeLongBreak, id: \.self) { index in
                    Capsule()
                        .fill(index < focus.completedRounds ? AnyShapeStyle(tintGradient) : AnyShapeStyle(Color.white.opacity(0.16)))
                        .frame(width: index < focus.completedRounds ? 18 : 8, height: 6)
                }
            }
            .help("Rounds done before the long break")
            Spacer(minLength: 0)
            Text(todayString)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
        }
    }

    private var todayString: String {
        let minutes = focus.today.focusSeconds / 60
        let time = minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
        let count = focus.today.sessions
        return "Today  \(time) · \(count) \(count == 1 ? "session" : "sessions")"
    }

    // MARK: Controls

    private var controls: some View {
        HStack(spacing: 8) {
            Button(action: focus.toggle) {
                Label(primaryTitle, systemImage: primaryIcon)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .frame(minWidth: 70)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 14)
                    .background(Capsule().fill(tintGradient))
                    .shadow(color: tint.opacity(0.30), radius: 6, y: 2)
                    .foregroundStyle(.black.opacity(0.85))
            }
            .buttonStyle(PressStyle())

            pillButton("Skip", icon: "forward.end.fill", help: "Finish this phase now and move on to the next one", action: focus.skip)
            pillButton("Reset", icon: "arrow.counterclockwise", help: "Stop and go back to the start of a fresh round", action: focus.reset)

            Spacer(minLength: 0)

            musicToggle
        }
    }

    private var primaryTitle: String {
        switch focus.runState {
        case .idle: "Start"
        case .running: "Pause"
        case .paused: "Resume"
        }
    }

    private var primaryIcon: String {
        focus.runState == .running ? "pause.fill" : "play.fill"
    }

    private func pillButton(_ title: String, icon: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .padding(.vertical, 7)
                .padding(.horizontal, 10)
                .glassCapsule()
                .foregroundStyle(.white.opacity(0.9))
        }
        .buttonStyle(PressStyle())
        .help(help)
    }

    /// Makes the music app follow the timer: it plays during focus and pauses on breaks.
    private var musicToggle: some View {
        Button { focus.musicFollowsTimer.toggle() } label: {
            HStack(spacing: 5) {
                Image(systemName: focus.musicFollowsTimer ? "checkmark" : "music.note")
                    .font(.system(size: 9, weight: .bold))
                Text("Music sync")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
            }
            .padding(.vertical, 7)
            .padding(.horizontal, 10)
            .background(Capsule().fill(focus.musicFollowsTimer ? tint.opacity(0.28) : Color.white.opacity(0.09)))
            .overlay(Capsule().strokeBorder(focus.musicFollowsTimer ? tint.opacity(0.7) : Color.white.opacity(0.1), lineWidth: 0.6))
            .foregroundStyle(focus.musicFollowsTimer ? tint : Color.white.opacity(0.7))
        }
        .buttonStyle(PressStyle())
        .help(focus.musicFollowsTimer
              ? "On: your music plays while you focus and pauses on breaks. Click to turn off."
              : "Off. Turn on to play your music while you focus and pause it on breaks.")
    }

    // MARK: Sound row (preset, background sound, volume)

    private var soundRow: some View {
        HStack(spacing: 8) {
            presetMenu
            soundControl
            volume
            Spacer(minLength: 0)
        }
    }

    private var presetMenu: some View {
        Menu {
            Picker("Timer", selection: $focus.presetID) {
                ForEach(FocusPreset.all) { preset in
                    Text("\(preset.name)  ·  \(preset.focusMinutes) min focus, \(preset.breakMinutes) min break").tag(preset.id)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "timer").font(.system(size: 10))
                Text(focus.preset.name).font(.system(size: 11, weight: .medium, design: .rounded))
                chevron
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 10)
            .glassCapsule()
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .modifier(HoverBrighten())
        .pointerCursor()
        .help("Focus and break lengths")
    }

    private var soundControl: some View {
        HStack(spacing: 4) {
            Button(action: focus.toggleAmbient) {
                Image(systemName: focus.isAmbientPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 9, weight: .bold))
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(focus.isAmbientPlaying ? AnyShapeStyle(tintGradient) : AnyShapeStyle(Color.white.opacity(0.14))))
                    .foregroundStyle(focus.isAmbientPlaying ? Color.black.opacity(0.85) : Color.white)
            }
            .buttonStyle(PressStyle())
            .help(focus.isAmbientPlaying ? "Stop background sound" : "Play background sound")

            Menu {
                Picker("Sound", selection: $focus.ambientSound) {
                    Label(AmbientSound.off.rawValue, systemImage: AmbientSound.off.icon).tag(AmbientSound.off)
                    ForEach(AmbientSound.Category.allCases) { category in
                        Section(category.rawValue) {
                            ForEach(AmbientSound.sounds(in: category)) { sound in
                                Label(sound.rawValue, systemImage: sound.icon).tag(sound)
                            }
                        }
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: focus.ambientSound.icon).font(.system(size: 10))
                    Text(focus.ambientSound == .off ? "Background sound" : focus.ambientSound.rawValue)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .lineLimit(1)
                    chevron
                }
                .padding(.trailing, 4)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .modifier(HoverBrighten())
            .pointerCursor()
            .help(focus.ambientSound.note ?? "Pick a background sound to play while you focus")
        }
        .padding(.vertical, 3)
        .padding(.leading, 4)
        .padding(.trailing, 6)
        .glassCapsule()
    }

    private var volume: some View {
        HStack(spacing: 5) {
            Image(systemName: "speaker.fill").font(.system(size: 9)).foregroundStyle(.secondary)
            Slider(value: $focus.ambientVolume, in: 0...1)
                .frame(width: 72)
                .controlSize(.mini)
                .tint(.white.opacity(0.85))
            Image(systemName: "speaker.wave.3.fill").font(.system(size: 9)).foregroundStyle(.secondary)
        }
        .opacity(focus.ambientSound == .off ? 0.35 : 1)
        .disabled(focus.ambientSound == .off)
        .grabCursor()
        .help("Background sound volume")
    }

    private var chevron: some View {
        Image(systemName: "chevron.down")
            .font(.system(size: 7, weight: .bold))
            .foregroundStyle(.secondary)
    }
}

// MARK: - Styling helpers

private extension View {
    /// A soft, translucent capsule like the controls in Apple's own apps.
    func glassCapsule() -> some View {
        background(Capsule().fill(Color.white.opacity(0.09)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 0.6))
    }
}

/// Hand cursor, a light brighten under the pointer, and a small shrink while pressed.
private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle().inset(by: -3))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
            .modifier(HoverBrighten())
            .pointerCursor()
    }
}

private struct HoverBrighten: ViewModifier {
    @State private var hovering = false
    func body(content: Content) -> some View {
        content
            .brightness(hovering ? 0.12 : 0)
            .onHover { inside in withAnimation(.easeOut(duration: 0.12)) { hovering = inside } }
    }
}

#Preview {
    FocusView().frame(width: 620, height: 150).background(.black)
}
