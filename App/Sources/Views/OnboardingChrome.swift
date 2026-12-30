import EventKit
import SwiftUI
import TicklerCore

/// The step list on the left: jumps to any step, checks the ones already passed and done.
struct OnboardingRail: View {
    let steps: [OnboardingStep]
    let position: Int
    let isDone: (OnboardingStep) -> Bool
    let select: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Set up Tickler").font(.system(size: 15, weight: .bold)).padding(.horizontal, 8).padding(.bottom, 12)
            ForEach(Array(steps.enumerated()), id: \.element) { index, step in
                Button { select(index) } label: { row(index, step) }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(index == position ? .isSelected : [])
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 22)
        .frame(width: 196, alignment: .leading)
        .background(Theme.sidebarBackground)
    }

    private func row(_ index: Int, _ step: OnboardingStep) -> some View {
        let isCurrent = index == position
        let checked = index < position && isDone(step)
        return HStack(spacing: 10) {
            ZStack {
                Circle().fill(checked ? Theme.verdictOk : isCurrent ? Theme.accent : Color.clear)
                Circle().strokeBorder(checked || isCurrent ? Color.clear : Color.secondary.opacity(0.5))
                if checked {
                    Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.onAccent)
                } else {
                    Text(verbatim: "\(index + 1)").font(.system(size: 11, weight: .bold))
                        .foregroundStyle(isCurrent ? Theme.onAccent : Color.secondary)
                }
            }
            .frame(width: 22, height: 22)
            Text(step.title).font(.system(size: 13)).foregroundStyle(isCurrent || index < position ? Color.primary : Color.secondary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(minHeight: 36)
        .background(isCurrent ? Color.primary.opacity(0.08) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
    }
}

struct OnboardingProgressBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geometry in
            Rectangle().fill(Theme.accent).frame(width: geometry.size.width * fraction)
        }
        .frame(height: 3)
        .background(Color.primary.opacity(0.08))
        .accessibilityHidden(true)
    }
}

/// A framed example of what a setting produces.
struct OnboardingSampleCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) { content }
            .padding(12)
            .frame(maxWidth: 400, alignment: .leading)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.1)))
            .accessibilityHidden(true)
    }
}

/// What a reminder's banner looks like, dimmed until notifications are allowed.
struct NotificationPreview: View {
    let active: Bool

    var body: some View {
        OnboardingSampleCard {
            Text(verbatim: "TICKLER · 10:30").font(.system(size: 11)).foregroundStyle(.secondary)
            Text("Check the rollout").fontWeight(.semibold)
            HStack(spacing: 8) {
                pill("Resume", filled: true)
                pill("Snooze", filled: false)
                pill("Done", filled: false)
            }
        }
        .opacity(active ? 1 : 0.5)
        .animation(.easeOut(duration: 0.3), value: active)
    }

    private func pill(_ title: LocalizedStringKey, filled: Bool) -> some View {
        Text(title)
            .font(.system(size: 12, weight: filled ? .semibold : .regular))
            .foregroundStyle(filled ? Theme.onAccent : Color.primary)
            .padding(.horizontal, 10).padding(.vertical, 3)
            .background(filled ? Theme.accent : Color.clear, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(filled ? Color.clear : Color.secondary.opacity(0.5)))
    }
}

/// The event a reminder becomes, following the calendar, availability and prefix as they are picked.
struct CalendarEventPreview: View {
    let prefix: String
    let busy: Bool
    let calendar: EKCalendar?

    var body: some View {
        let color = calendar.flatMap(\.cgColor).map { Color(cgColor: $0) } ?? Theme.accent
        VStack(alignment: .leading, spacing: 6) {
            Text(calendar?.title ?? String(localized: "No calendar chosen")).font(.system(size: 11)).foregroundStyle(.secondary)
                .lineLimit(1)
            hour("10:00")
            Text(CalendarPlanner.eventTitle(String(localized: "Check the rollout"), prefix: prefix))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(busy ? Theme.onAccent : Color.primary)
                .lineLimit(2)
                .padding(.horizontal, 8).padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(color.opacity(busy ? 1 : 0.18), in: RoundedRectangle(cornerRadius: 6))
                .overlay(
                    RoundedRectangle(cornerRadius: 6).strokeBorder(color, style: StrokeStyle(lineWidth: 1, dash: busy ? [] : [4, 3]))
                )
            hour("11:00")
            Text(busy ? "Blocks the time for others." : "Leaves the time open to others.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(width: 200, alignment: .leading)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.1)))
        .opacity(calendar == nil ? 0.5 : 1)
        .accessibilityHidden(true)
    }

    private func hour(_ label: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Divider()
            Text(verbatim: label).font(.system(size: 10)).foregroundStyle(.secondary)
        }
    }
}

/// The closing screen: what was set, and in yellow what is still to do.
struct OnboardingSummary: View {
    struct Row: Identifiable {
        let label: LocalizedStringKey
        /// Nil when the step was left undone.
        let value: String?
        /// An optional setting left empty reads "None", not as something still to do.
        var optional = false
        let id = UUID()
    }

    let rows: [Row]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 40)).foregroundStyle(Theme.verdictOk)
                .accessibilityHidden(true)
            Text("You are set").font(.system(size: 24, weight: .bold))
            Text("Everything here can be changed later in Settings.").font(.system(size: 13)).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                ForEach(rows) { row in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.label).font(.system(size: 11)).foregroundStyle(.secondary)
                        Text(row.value ?? (row.optional ? String(localized: "None") : String(localized: "Not done yet")))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(row.value == nil && !row.optional ? Theme.verdictWatch : Color.primary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.12)))
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
