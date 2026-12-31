import ExpoModulesCore
import ExpoUI
import SwiftUI

enum DayState: String, Enumerable {
  case logged
  case progress
  case met
  case over
}

/// What a day is marked with: a ring for a goal, or a stroke for each workout.
struct DayMarkerRecord: Record {
  /// yyyy-MM-dd
  @Field var day: String = ""
  /// How much of the ring is drawn, 0 to 1.
  @Field var fraction: Double = 1
  @Field var state: DayState = .logged
  /// One stroke for each, in place of the ring.
  @Field var strokes: [Color] = []
  /// What VoiceOver says about the day.
  @Field var spoken: String = ""
}

final class CalendarStripProps: UIBaseViewProps {
  /// The day the strip is on, as yyyy-MM-dd.
  @Field var selectedDay: String = ""
  @Field var showsSelection: Bool = true
  @Field var markers: [DayMarkerRecord] = []
  /// Without the strip, only the month calendar it opens.
  @Field var showsStrip: Bool = true
  /// Days as rings with a dot under the one picked, the last seven at first, in place of capsules by the week.
  @Field var showsRings: Bool = false
  /// Whether the month calendar is open.
  @Field var isExpanded: Bool = false
  @Field var progressColor: Color = .accentColor
  @Field var title: String = ""
  @Field var todayLabel: String = ""
  @Field var closeLabel: String = ""
  var onDaySelected = EventDispatcher()
  var onExpandedChange = EventDispatcher()
}

/// The week strip above Training and Nutrition, and the month calendar it opens (`CalendarHeaderView` at tag `swift-final`).
struct CalendarStripView: ExpoSwiftUI.View {
  @ObservedObject var props: CalendarStripProps

  /// The leftmost day on screen; six more follow it.
  @State private var leadingDay: Date?
  @State private var today = Calendar.current.startOfDay(for: .now)
  @State private var isExpanded = false
  @ScaledMetric(relativeTo: .subheadline) private var capsuleHeight: CGFloat = 84
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Namespace private var dots

  private static let visibleDays = 7
  static let sideMargin: CGFloat = 16 - CalendarDayCell.capsuleInset
  private let calendar = Calendar.current

  private var rowHeight: CGFloat { props.showsRings ? DayRingCell.height : capsuleHeight }

  private var selected: Date { DayKey.date(props.selectedDay) ?? today }

  var body: some View {
    let markers = Dictionary(props.markers.map { ($0.day, $0) }, uniquingKeysWith: { $1 })
    ZStack {
      if props.showsStrip {
        strip(markers)
      } else {
        Color.clear.frame(height: 0)
      }
    }
    .onAppear {
      if leadingDay == nil { leadingDay = leading(for: selected) }
      isExpanded = props.isExpanded
    }
    .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
      today = calendar.startOfDay(for: .now)
    }
    // Follows a day picked elsewhere, but never moves under a finger that tapped a visible one.
    .onChange(of: props.selectedDay) {
      if !isVisible(selected) { withAnimation { leadingDay = leading(for: selected) } }
    }
    .onChange(of: props.isExpanded) { isExpanded = props.isExpanded }
    .onChange(of: isExpanded) {
      if isExpanded != props.isExpanded { props.onExpandedChange(["isExpanded": isExpanded]) }
    }
    .sheet(isPresented: $isExpanded) {
      MonthCalendar(
        selected: props.showsSelection ? selected : nil,
        opensOn: selected,
        today: today,
        markers: markers,
        progressColor: props.progressColor,
        title: props.title,
        todayLabel: props.todayLabel,
        closeLabel: props.closeLabel
      ) { day in
        isExpanded = false
        props.onDaySelected(["day": DayKey.key(day)])
      }
      .presentationDetents([.height(520), .large])
      .presentationDragIndicator(.visible)
    }
  }

  private func strip(_ markers: [String: DayMarkerRecord]) -> some View {
    ScrollView(.horizontal) {
      LazyHStack(spacing: 0) {
        ForEach(days, id: \.self) { day in
          cell(day, marker: markers[DayKey.key(day)]) { props.onDaySelected(["day": DayKey.key(day)]) }
            .containerRelativeFrame(.horizontal, count: Self.visibleDays, span: 1, spacing: 0)
        }
      }
      .scrollTargetLayout()
      .animation(props.showsRings && !reduceMotion ? .snappy(duration: 0.35) : nil, value: props.selectedDay)
    }
    .frame(height: rowHeight)
    // A content margin rather than padding, so the days still scroll out to the screen's edges.
    .contentMargins(.horizontal, Self.sideMargin, for: .scrollContent)
    .scrollIndicators(.hidden)
    .scrollPosition(id: $leadingDay, anchor: .leading)
    .scrollTargetBehavior(.viewAligned)
    .overlay(alignment: isTodayAhead ? .trailing : .leading) { returnToToday }
  }

  /// A year back from the earlier of the selected day and today, to 100 days past the later one.
  private var days: [Date] {
    let first = weekStart(calendar.date(byAdding: .day, value: -365, to: min(selected, today)) ?? today)
    let last = calendar.date(byAdding: .day, value: 100, to: max(selected, today)) ?? today
    let count = calendar.dateComponents([.day], from: first, to: last).day ?? 0
    return (0...max(count, 0)).compactMap { calendar.date(byAdding: .day, value: $0, to: first) }
  }

  private func weekStart(_ day: Date) -> Date {
    calendar.dateInterval(of: .weekOfYear, for: day)?.start ?? day
  }

  /// The day at the leading edge that shows `day`: the first of its week, or for rings the one that puts it last.
  private func leading(for day: Date) -> Date {
    props.showsRings ? calendar.date(byAdding: .day, value: 1 - Self.visibleDays, to: day) ?? day : weekStart(day)
  }

  private func isVisible(_ day: Date) -> Bool {
    guard let leadingDay, let last = calendar.date(byAdding: .day, value: Self.visibleDays - 1, to: leadingDay) else { return true }
    return day >= leadingDay && day <= last
  }

  private var isTodayAhead: Bool { leadingDay.map { today > $0 } ?? false }

  private func cell(_ day: Date, marker: DayMarkerRecord?, action: @escaping () -> Void) -> some View {
    Group {
      if props.showsRings {
        DayRingCell(
          day: day,
          marker: marker,
          isToday: day == today,
          isRecent: day <= today && day >= leading(for: today),
          isSelected: props.showsSelection && day == selected,
          todayLabel: props.todayLabel,
          color: props.progressColor,
          dots: dots
        )
      } else {
        CalendarDayCell(
          day: day,
          marker: marker,
          isToday: day == today,
          isSelected: props.showsSelection && day == selected,
          todayLabel: props.todayLabel,
          progressColor: props.progressColor
        )
      }
    }
    .onTapGesture(perform: action)
    .accessibilityAddTraits(.isButton)
  }

  /// Over the edge that today lies beyond, once it has scrolled away.
  private var returnToToday: some View {
    let isHidden = isVisible(today)
    return Button {
      withAnimation { leadingDay = leading(for: today) }
    } label: {
      Image(systemName: isTodayAhead ? "chevron.forward" : "chevron.backward")
        .font(.title3.weight(.semibold))
        .foregroundStyle(.background)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Capsule().fill(.primary).padding(.horizontal, CalendarDayCell.capsuleInset) }
    }
    .buttonStyle(.plain)
    .containerRelativeFrame(.horizontal) { length, _ in (length - 2 * Self.sideMargin) / CGFloat(Self.visibleDays) }
    .padding(.horizontal, Self.sideMargin)
    .padding(.top, props.showsRings ? 0 : 8)
    .padding(.bottom, props.showsRings ? DayRingCell.height - DayRingCell.ring : 8)
    .opacity(isHidden ? 0 : 1)
    .allowsHitTesting(!isHidden)
    .accessibilityHidden(isHidden)
    .animation(.easeInOut(duration: 0.2), value: isHidden)
    .accessibilityLabel(props.todayLabel)
  }
}

enum DayKey {
  static func date(_ key: String) -> Date? {
    let parts = key.split(separator: "-").compactMap { Int($0) }
    guard parts.count == 3 else { return nil }
    // Keys are Gregorian, whatever calendar the device shows.
    return Calendar(identifier: .gregorian).date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
  }

  static func key(_ day: Date) -> String {
    let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: day)
    return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
  }
}

/// One day, in the strip and in the month calendar.
struct CalendarDayCell: View {
  let day: Date
  let marker: DayMarkerRecord?
  let isToday: Bool
  let isSelected: Bool
  let todayLabel: String
  let progressColor: Color

  /// The cell keeps its full width to tap; only its capsule is narrower.
  static let capsuleInset: CGFloat = 8
  private static let ringWidth: CGFloat = 2

  var body: some View {
    VStack(spacing: 2) {
      Text(day, format: .dateTime.day())
        .font(.body)
        .foregroundStyle(isToday ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
      Text(day, format: .dateTime.weekday(.short))
        .font(.subheadline)
        .foregroundStyle(.secondary)
      // Always in the layout, so today's cell is as tall as the others.
      Circle()
        .fill(isToday ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear))
        .frame(width: 4, height: 4)
    }
    .monospacedDigit()
    .fontWeight(isToday ? .semibold : .regular)
    .padding(.vertical, 12)
    .frame(maxWidth: .infinity)
    .background { outline.padding(.horizontal, Self.capsuleInset) }
    .contentShape(.rect)
    .animation(.easeInOut(duration: 0.2), value: isSelected)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
    .accessibilityValue([isToday ? todayLabel : nil, marker?.spoken].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  @ViewBuilder
  private var outline: some View {
    let strokes = marker?.strokes ?? []
    ZStack {
      if isSelected {
        Capsule().fill(.fill.secondary)
      } else if strokes.isEmpty {
        Capsule().inset(by: Self.ringWidth / 2).stroke(.fill.secondary, lineWidth: Self.ringWidth)
      }
      if !strokes.isEmpty {
        ForEach(strokes.indices, id: \.self) { index in
          CapsuleSegment(index: index, count: strokes.count, gap: 4, inset: Self.ringWidth / 2)
            .stroke(strokes[index], style: StrokeStyle(lineWidth: Self.ringWidth, lineCap: strokes.count > 1 ? .butt : .round))
        }
      } else if let marker {
        Capsule()
          .inset(by: Self.ringWidth / 2)
          .trim(from: 0, to: marker.fraction)
          .stroke(color(marker.state), style: StrokeStyle(
            lineWidth: Self.ringWidth,
            lineCap: .round,
            // Dashed as well as red, so color is not the only difference from a goal met.
            dash: marker.state == .over ? [Self.ringWidth * 1.5, Self.ringWidth * 1.5] : []
          ))
      }
    }
  }

  private func color(_ state: DayState) -> AnyShapeStyle {
    switch state {
    case .logged: AnyShapeStyle(.tint)
    case .progress: AnyShapeStyle(progressColor)
    case .met: AnyShapeStyle(Color.green.opacity(0.5))
    case .over: AnyShapeStyle(Color.red.opacity(0.5))
    }
  }
}

/// A day as a ring that fills toward its goal, with a dot under the one picked.
private struct DayRingCell: View {
  let day: Date
  let marker: DayMarkerRecord?
  let isToday: Bool
  /// One of the last seven, which its weekday's letter is enough to name.
  let isRecent: Bool
  let isSelected: Bool
  let todayLabel: String
  let color: Color
  let dots: Namespace.ID

  static let ring: CGFloat = 40
  static let height: CGFloat = 58
  private static let line: CGFloat = 4
  private static let dot: CGFloat = 6

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    let fraction = marker?.fraction ?? 0
    let format: Date.FormatStyle = isRecent ? .dateTime.weekday(.narrow) : .dateTime.day()
    VStack(spacing: 6) {
      ZStack {
        Circle().inset(by: Self.line / 2).stroke(Color(uiColor: .systemFill), lineWidth: Self.line)
        Circle()
          .inset(by: Self.line / 2)
          .trim(from: 0, to: fraction)
          .stroke(color, style: StrokeStyle(lineWidth: Self.line, lineCap: .round))
          .rotationEffect(.degrees(-90))
          .animation(reduceMotion ? nil : .smooth(duration: 0.7), value: fraction)
        Text(day, format: format)
          .font(.footnote.weight(isSelected ? .heavy : .medium))
          .foregroundStyle(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
      }
      .frame(width: Self.ring, height: Self.ring)
      ZStack {
        if isSelected {
          Circle().fill(.primary).matchedGeometryEffect(id: "picked", in: dots)
        }
      }
      .frame(width: Self.dot, height: Self.dot)
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity)
    // The letters can't outgrow their rings.
    .dynamicTypeSize(...DynamicTypeSize.xLarge)
    .contentShape(.rect)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
    .accessibilityValue([isToday ? todayLabel : nil, marker?.spoken].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

/// One of `count` equal strokes around a capsule, clockwise from the top.
private struct CapsuleSegment: Shape {
  let index: Int
  let count: Int
  let gap: CGFloat
  let inset: CGFloat

  func path(in rect: CGRect) -> Path {
    let rect = rect.insetBy(dx: inset, dy: inset)
    let radius = min(rect.width, rect.height) / 2
    var outline = Path()
    outline.move(to: CGPoint(x: rect.midX, y: rect.minY))
    outline.addRelativeArc(center: CGPoint(x: rect.maxX - radius, y: rect.minY + radius), radius: radius, startAngle: .degrees(-90), delta: .degrees(90))
    outline.addRelativeArc(center: CGPoint(x: rect.maxX - radius, y: rect.maxY - radius), radius: radius, startAngle: .degrees(0), delta: .degrees(90))
    outline.addRelativeArc(center: CGPoint(x: rect.minX + radius, y: rect.maxY - radius), radius: radius, startAngle: .degrees(90), delta: .degrees(90))
    outline.addRelativeArc(center: CGPoint(x: rect.minX + radius, y: rect.minY + radius), radius: radius, startAngle: .degrees(180), delta: .degrees(90))
    outline.closeSubpath()
    guard count > 1 else { return outline }
    let perimeter = 2 * (rect.width + rect.height - 4 * radius) + 2 * .pi * radius
    let halfGap = perimeter > 0 ? gap / perimeter / 2 : 0
    return outline.trimmedPath(from: CGFloat(index) / CGFloat(count) + halfGap, to: CGFloat(index + 1) / CGFloat(count) - halfGap)
  }
}

/// The strip's calendar by month, in a sheet.
private struct MonthCalendar: View {
  let selected: Date?
  let opensOn: Date
  let today: Date
  let markers: [String: DayMarkerRecord]
  let progressColor: Color
  let title: String
  let todayLabel: String
  let closeLabel: String
  let onSelect: (Date) -> Void

  @Environment(\.dismiss) private var dismiss
  private let calendar = Calendar.current

  var body: some View {
    NavigationStack {
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(spacing: 16) {
            ForEach(months, id: \.self) { month in
              VStack(spacing: 8) {
                Text(month, format: .dateTime.month(.wide).year())
                  .font(.headline)
                  .accessibilityAddTraits(.isHeader)
                  .frame(maxWidth: .infinity, alignment: .leading)
                  .padding(.horizontal, 28)
                grid(month)
              }
              .id(month)
            }
          }
        }
        .scrollIndicators(.hidden)
        .task {
          // After the first layout: the lazy stack has not built the month before it.
          await Task.yield()
          proxy.scrollTo(monthStart(opensOn), anchor: .top)
        }
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button(closeLabel, systemImage: "xmark") { dismiss() }
          }
          ToolbarItem(placement: .topBarTrailing) {
            Button(todayLabel) { withAnimation { proxy.scrollTo(monthStart(today), anchor: .top) } }
          }
        }
      }
      .navigationTitle(title)
      .navigationBarTitleDisplayMode(.inline)
    }
  }

  private func monthStart(_ day: Date) -> Date {
    calendar.dateInterval(of: .month, for: day)?.start ?? day
  }

  /// Two years back from the earlier of the opening month and today, to a year ahead of today.
  private var months: [Date] {
    let first = calendar.date(byAdding: .month, value: -24, to: monthStart(min(opensOn, today))) ?? today
    let count = calendar.dateComponents([.month], from: first, to: monthStart(max(opensOn, today))).month ?? 0
    return (0...(count + 12)).compactMap { calendar.date(byAdding: .month, value: $0, to: first) }
  }

  private func grid(_ month: Date) -> some View {
    let days = calendar.range(of: .day, in: .month, for: month)?.count ?? 0
    let blanks = (calendar.component(.weekday, from: month) - calendar.firstWeekday + 7) % 7
    return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 8) {
      ForEach(0..<(blanks + days), id: \.self) { index in
        if index >= blanks, let day = calendar.date(byAdding: .day, value: index - blanks, to: month) {
          CalendarDayCell(
            day: day,
            marker: markers[DayKey.key(day)],
            isToday: day == today,
            isSelected: day == selected,
            todayLabel: todayLabel,
            progressColor: progressColor
          )
          .onTapGesture { onSelect(day) }
          .accessibilityAddTraits(.isButton)
        } else {
          Color.clear.frame(height: 1)
        }
      }
    }
    .padding(.horizontal, CalendarStripView.sideMargin)
  }
}
