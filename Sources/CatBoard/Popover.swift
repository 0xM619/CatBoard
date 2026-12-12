import SwiftUI

extension Preset {
  var symbol: String {
    switch self {
    case .cat: return "pawprint.fill"
    case .movie: return "film"
    case .reading: return "book.fill"
    case .cleaning: return "sparkles"
    case .custom: return "slider.horizontal.3"
    }
  }
}

struct Brand: View {
  var body: some View {
    HStack(spacing: 7) {
      Cat().stroke(style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
        .frame(width: 23, height: 23).foregroundStyle(.teal)
      Text("CatBoard").font(.system(size: 17, weight: .bold, design: .rounded))
    }
    .accessibilityElement(children: .combine)
  }
}

struct StatusBanner: View {
  let locked: Bool
  let heading: String
  let detail: String
  @Environment(\.colorScheme) private var scheme
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var hidden = false
  private var night: Bool { locked || scheme == .dark }
  private var sky: [Color] {
    if locked {
      return [Color(red: 0.14, green: 0.15, blue: 0.33), Color(red: 0.29, green: 0.31, blue: 0.57)]
    }
    if night {
      return [Color(red: 0.08, green: 0.23, blue: 0.24), Color(red: 0.08, green: 0.36, blue: 0.37)]
    }
    return [Color(red: 0.83, green: 0.97, blue: 0.94), Color(red: 0.66, green: 0.88, blue: 0.9)]
  }
  var body: some View {
    ZStack(alignment: .trailing) {
      LinearGradient(colors: sky, startPoint: .topLeading, endPoint: .bottomTrailing)
      Circle().fill(.white.opacity(0.09)).frame(width: 163).offset(x: 12, y: 34)
      Image(systemName: locked ? "moon.stars.fill" : "sun.max.fill")
        .font(.system(size: 21)).foregroundStyle(locked ? Color.yellow : Color.orange)
        .offset(x: -20, y: -32)
      Image(systemName: locked ? "sparkles" : "cloud.fill")
        .font(.title3).foregroundStyle(.white.opacity(0.8)).offset(x: -120, y: -28)
      Companion(asleep: locked).disabled(hidden).frame(width: 138).offset(x: -5, y: 8)
      VStack(alignment: .leading, spacing: 6) {
        Label(heading, systemImage: locked ? "lock.fill" : "lock.open.fill")
          .font(.system(size: 13, weight: .semibold, design: .rounded)).opacity(0.88)
        Text(detail).font(.system(size: 23, weight: .bold, design: .rounded))
          .monospacedDigit().lineLimit(1).minimumScaleFactor(0.64)
          .contentTransition(reduced ? .identity : .numericText(countsDown: true))
          .animation(reduced ? nil : .easeOut(duration: 0.22), value: detail)
      }.foregroundStyle(night ? Color.white : Color(red: 0.04, green: 0.25, blue: 0.26))
        .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 16).padding(
          .trailing, 145)
    }
    .onReceive(NotificationCenter.default.publisher(for: NSPopover.didCloseNotification)) { _ in
      hidden = true
    }
    .onReceive(NotificationCenter.default.publisher(for: NSPopover.willShowNotification)) { _ in
      hidden = false
    }
    .frame(height: 110).clipShape(RoundedRectangle(cornerRadius: 18))
    .animation(reduced ? nil : .easeInOut(duration: 0.3), value: locked)
  }
}

private struct QuickDuration: View {
  @ObservedObject var app: Coordinator
  @State private var editing = false
  let durations = [30, 60, 120, 180]
  var body: some View {
    VStack(alignment: .leading, spacing: 9) {
      HStack {
        Label("Auto-unlock", systemImage: "timer")
        Spacer()
        Text(
          app.duration < 60 || app.duration % 60 != 0
            ? "\(app.duration) min" : "\(app.duration/60) hr"
        )
        .foregroundStyle(.secondary).monospacedDigit()
      }
      HStack(spacing: 6) {
        ForEach(durations, id: \.self) { minutes in
          choice(
            minutes == 30 ? "30m" : "\(minutes/60)h", selected: !editing && app.duration == minutes
          ) {
            editing = false
            if minutes != app.minutes { app.minutes = minutes }
          }
        }
        choice("Other", selected: editing || !durations.contains(app.duration)) { editing.toggle() }
      }
      if editing || !durations.contains(app.duration) {
        HStack {
          Text("Minutes")
          Spacer()
          TextField(
            "Minutes",
            value: Binding(get: { app.duration }, set: { app.minutes = min(1440, max(1, $0)) }),
            format: .number.grouping(.never)
          )
          .multilineTextAlignment(.trailing).frame(width: 65)
          Stepper("Minutes", value: $app.minutes, in: 1...1440).labelsHidden()
        }
      }
    }.onChange(of: app.preset) { _, value in if value != .custom { editing = false } }
  }
  func choice(_ name: String, selected: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(name).font(.system(size: 12, weight: .semibold, design: .rounded))
        .frame(maxWidth: .infinity).frame(height: 28)
        .foregroundStyle(selected ? Color.white : Color.primary)
        .background(
          selected ? Color.sea : Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 8)
        )
        .contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
  }
}

extension Color {
  static let sea = Color(red: 0.02, green: 0.43, blue: 0.42)
}

private struct PrimaryAction: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) var reduced
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 43)
      .foregroundStyle(.white).background(
        Color.sea.gradient, in: RoundedRectangle(cornerRadius: 12)
      )
      .opacity(configuration.isPressed ? 0.8 : 1)
      .scaleEffect(configuration.isPressed && !reduced ? 0.98 : 1)
      .animation(reduced ? nil : .easeOut(duration: 0.14), value: configuration.isPressed)
  }
}

struct Summary: View {
  @ObservedObject var app: Coordinator
  let settings: () -> Void
  let close: () -> Void
  private var locked: Bool { app.phase == .locked }
  private var setup: Bool { !app.tested || !app.ready }
  private var detail: String {
    switch app.phase {
    case .idle: return setup ? "Finish setup" : "Unlocked"
    case .delaying: return "Locking in \(max(1,app.remaining))s"
    case .waiting: return "Release keys"
    case .starting: return "Connecting…"
    case .stopping: return "Unlocking…"
    case .locked:
      return String(
        format: "%d:%02d:%02d", app.remaining / 3600, app.remaining / 60 % 60, app.remaining % 60)
    }
  }
  private var heading: String {
    if app.testing { return "Safety test" }
    if locked { return "Locked · time left" }
    return app.active ? "CatBoard" : app.preset.rawValue
  }
  private var action: String {
    if locked { return "Unlock" }
    if app.active { return "Cancel lock" }
    return setup ? "Open setup" : "Lock CatBoard"
  }
  private var shortcut: String? {
    if locked { return app.chords.unlock.label }
    if app.phase == .delaying || app.phase == .waiting || (!app.active && !setup) {
      return app.chords.lock.label
    }
    return nil
  }
  private var devices: String {
    switch app.mode {
    case .keyboardOnly: return "Built-in keyboard only"
    case .internalOnly: return "Built-in keyboard and trackpad"
    case .allPointers: return "Built-in keyboard and all pointers"
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Brand()
        Spacer()
        Button(action: settings) { Image(systemName: "gearshape").font(.title3) }
          .buttonStyle(.plain).help("Settings").accessibilityLabel("Settings").disabled(app.active)
      }
      StatusBanner(locked: locked, heading: heading, detail: detail)
      Button {
        if app.active {
          app.stop()
        } else if setup {
          settings()
        } else {
          close()
          app.start()
        }
      } label: {
        HStack {
          Label(
            action,
            systemImage: locked
              ? "lock.open.fill" : app.active ? "xmark" : setup ? "arrow.right.circle" : "lock.fill"
          ).font(.headline)
          Spacer()
          if let shortcut {
            Text(shortcut).font(.system(size: 13, weight: .semibold)).padding(.horizontal, 7)
              .padding(.vertical, 3).background(
                .white.opacity(0.16), in: RoundedRectangle(cornerRadius: 6))
          }
        }.contentShape(Rectangle())
      }.buttonStyle(PrimaryAction())
      if !app.active {
        HStack {
          Label("Preset", systemImage: app.preset.symbol)
          Spacer()
          PresetPicker(app: app).labelsHidden().fixedSize()
        }
      }
      Label(devices, systemImage: "keyboard").font(.callout).foregroundStyle(.secondary)
      if app.active {
        if locked && app.canExtend {
          Button {
            app.extendLock()
          } label: {
            HStack {
              Label("Add 30 minutes", systemImage: "plus.circle")
              Spacer()
              Text(app.chords.extend.label)
            }
          }.controlSize(.large)
        }
        Text("Emergency unlock · Hold ⌃⌥⌘ Esc for 5 seconds").font(.callout).foregroundStyle(
          .secondary)
      } else {
        Divider()
        QuickDuration(app: app)
        Toggle(isOn: $app.delayed) {
          Label("5-second delay", systemImage: "hourglass").frame(
            maxWidth: .infinity, alignment: .leading)
        }.toggleStyle(.switch)
        if let message = app.message {
          Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      Divider()
      HStack {
        Label(
          app.ready && app.tested ? "Setup complete" : "Setup needed",
          systemImage: app.ready && app.tested ? "checkmark.circle.fill" : "exclamationmark.circle"
        )
        .foregroundStyle(.secondary)
        Spacer()
        Button("Quit CatBoard") { NSApp.terminate(nil) }.buttonStyle(.plain)
      }.font(.callout)
    }.padding(16).frame(width: 354).onAppear { app.refresh() }
  }
}
