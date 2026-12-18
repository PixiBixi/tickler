import SwiftUI
import TicklerCore

/// One line under the day strip: what is left today, then when the next reminder comes and how full that day is.
struct DaySummaryLine: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let calendar = Calendar.current
        let endOfToday = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: model.now)) ?? model.now
        let pending = model.open.filter { !$0.isWaiting }
        let left = pending.count { $0.dueAt < endOfToday }
        let next = model.nextReminder
        HStack(spacing: 8) {
            Image(systemName: left == 0 ? "checkmark.circle" : "circle.dotted")
                .font(.system(size: 12))
                .foregroundStyle(left == 0 ? Theme.verdictOk : Theme.accent)
            (headline(left: left) + details(next: next, calendar: calendar))
                .font(.system(size: 12))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
    }

    private func headline(left: Int) -> Text {
        let overdue = model.overdueCount
        if left == 0 {
            return Text("All done").fontWeight(.semibold)
        }
        if overdue > 0 {
            return Text("\(left) left today, \(overdue) overdue").fontWeight(.semibold)
        }
        return Text("\(left) left today").fontWeight(.semibold)
    }

    private func details(next: Reminder?, calendar: Calendar) -> Text {
        guard let next else { return Text(verbatim: "") }
        let sameDay = model.open.count { !$0.isWaiting && calendar.isDate($0.dueAt, inSameDayAs: next.dueAt) }
        let when = Format.dueLabel(next.dueAt, now: model.now)
        if calendar.isDate(next.dueAt, inSameDayAs: model.now) || sameDay < 2 {
            return Text(verbatim: " · ").foregroundStyle(.tertiary) + Text("next \(when)").foregroundStyle(.secondary)
        }
        return Text(verbatim: " · ").foregroundStyle(.tertiary)
            + Text("next \(when), \(sameDay) that day").foregroundStyle(.secondary)
    }
}
