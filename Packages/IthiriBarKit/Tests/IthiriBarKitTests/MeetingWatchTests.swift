import Foundation
import Testing
@testable import IthiriBarKit

@Test func meetingWatchMinutesAndOverlaps() {
    let now = Date(timeIntervalSince1970: 1000)
    func meeting(_ id: String, _ seconds: TimeInterval, allDay: Bool = false) -> AgendaEvent {
        AgendaEvent(id: id, title: id, start: now.addingTimeInterval(seconds), end: now.addingTimeInterval(seconds + 3600),
                    isAllDay: allDay, account: "", calendarID: "")
    }
    let first = meeting("first", 300)
    let second = meeting("second", 192)
    var watch = MeetingWatch()
    #expect(watch.observe([first, second, meeting("all-day", 120, allDay: true), meeting("started", -1)], now: now).map(\.minutesLeft) == [5, 4])
    #expect(watch.observe([first, second], now: now.addingTimeInterval(61)).map(\.minutesLeft) == [4, 3])
    #expect(watch.observe([first, second], now: now.addingTimeInterval(61)).isEmpty)
    #expect(watch.observe([first, second], now: now.addingTimeInterval(130)).map(\.minutesLeft) == [3, 2])
    #expect(watch.observe([first, second], now: now.addingTimeInterval(61)).isEmpty)
    #expect(watch.observe([first, second], now: now.addingTimeInterval(250)).map(\.minutesLeft) == [1])
    #expect(watch.observe([first, second], now: now.addingTimeInterval(300)).isEmpty)
}

@Test func meetingWatchForgetsEventsThatLeave() {
    let now = Date(timeIntervalSince1970: 1000)
    let meeting = AgendaEvent(id: "one", title: "One", start: now.addingTimeInterval(180), end: now.addingTimeInterval(3600),
                              isAllDay: false, account: "", calendarID: "")
    var watch = MeetingWatch()
    #expect(watch.observe([meeting], now: now).map(\.minutesLeft) == [3])
    #expect(watch.observe([], now: now).isEmpty)
    #expect(watch.observe([meeting], now: now).map(\.minutesLeft) == [3])
}
