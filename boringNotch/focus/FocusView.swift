//
//  FocusView.swift
//  The "Focus" tab shown inside the open notch.
//

import SwiftUI

struct FocusView: View {
    @ObservedObject private var focus = FocusManager.shared

    var body: some View {
        HStack(spacing: 22) {
            timerRing
            VStack(alignment: .leading, spacing: 10) {
                header
                controls
                options
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 6)
    }

    // MARK: Timer ring

    private var timerRing: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.12), lineWidth: 7)
            Circle()
                .trim(from: 0, to: focus.progress)
                .stroke(ringColor, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.25), value: focus.progress)
            VStack(spacing: 2) {
                Text(timeString)
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                Text(focus.phase.title)
                    .font(.caption2)
                    .foregroundStyle(.gray)
            }
        }
        .frame(width: 118, height: 118)
    }

    private var ringColor: Color {
        focus.phase.isBreak ? .green : .orange
    }

    private var timeString: String {
        String(format: "%02d:%02d", focus.remainingSeconds / 60, focus.remainingSeconds % 60)
    }

    // MARK: Header (rounds + today)

    private var header: some View {
        HStack(spacing: 10) {
            HStack(spacing: 5) {
                ForEach(0..<focus.preset.roundsBeforeLongBreak, id: \.self) { index in
                    Circle()
                        .fill(index < focus.completedRounds ? Color.orange : Color.white.opacity(0.18))
                        .frame(width: 8, height: 8)
                }
            }
            Spacer(minLength: 0)
            Text(todayString)
                .font(.caption)
                .foregroundStyle(.gray)
        }
    }

    private var todayString: String {
        let minutes = focus.today.focusSeconds / 60
        let time = minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
        return "Today: \(time) · \(focus.today.sessions) sessions"
    }

    // MARK: Controls

    private var controls: some View {
        HStack(spacing: 12) {
            Button(action: focus.toggle) {
                Label(primaryTitle, systemImage: primaryIcon)
                    .font(.system(size: 13, weight: .semibold))
                    .frame(minWidth: 84)
                    .padding(.vertical, 7)
                    .padding(.horizontal, 12)
                    .background(Capsule().fill(Color.orange))
                    .foregroundStyle(.black)
            }
            .buttonStyle(.plain)

            iconButton("forward.end.fill", help: "Skip to next phase", action: focus.skip)
            iconButton("arrow.counterclockwise", help: "Reset", action: focus.reset)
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

    private func iconButton(_ name: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 30, height: 30)
                .background(Circle().fill(Color.white.opacity(0.12)))
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .help(help)
    }

    // MARK: Options (preset + sound)

    private var options: some View {
        HStack(spacing: 10) {
            Menu {
                ForEach(FocusPreset.all) { preset in
                    Button(preset.name) { focus.presetID = preset.id }
                }
            } label: {
                Label(focus.preset.name, systemImage: "timer")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Button(action: focus.toggleAmbient) {
                Image(systemName: focus.isAmbientPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 18))
            }
            .buttonStyle(.plain)
            .help(focus.isAmbientPlaying ? "Stop background sound" : "Play background sound")

            Menu {
                ForEach(AmbientSound.allCases) { sound in
                    Button {
                        focus.ambientSound = sound
                    } label: {
                        Label(sound.rawValue, systemImage: sound.icon)
                    }
                }
            } label: {
                Label(focus.ambientSound.rawValue, systemImage: focus.ambientSound.icon)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Toggle(isOn: $focus.musicFollowsTimer) {
                Label("Music", systemImage: "music.note")
            }
            .toggleStyle(.button)
            .controlSize(.small)
            .help("Play music while focusing and pause it on breaks")

            if focus.ambientSound != .off {
                Slider(value: $focus.ambientVolume, in: 0...1)
                    .frame(width: 70)
                    .controlSize(.mini)
            }
            Spacer(minLength: 0)
        }
        .font(.caption)
        .foregroundStyle(.white)
    }
}

#Preview {
    FocusView().frame(width: 600, height: 150).background(.black)
}
