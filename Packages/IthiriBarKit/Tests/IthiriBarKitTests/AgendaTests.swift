import Foundation
import Testing
@testable import IthiriBarKit

@Test func meetingLinkValidation() {
    let bad = ["https://meet.google.com.evil.example/", "https://evilzoom.us/", "http://zoom.us/", "https://meet.google.com@evil.example/"]
    #expect(MeetingLink.find(in: bad) == nil)
    #expect(MeetingLink.find(in: [#"<a href="https://meet.google.com/abc">join</a>"#])?.host == "meet.google.com")
    #expect(MeetingLink.find(in: ["Join https://zoom.us/j/123). "])?.absoluteString == "https://zoom.us/j/123")
}
@Test func agendaGroupsEvents() {
    let now = Date(timeIntervalSince1970: 100000)
    let event = AgendaEvent(id: "a", title: "Call", start: now, end: now.addingTimeInterval(3600), isAllDay: false, account: "Work", calendarID: "one")
    let agenda = Agenda(events: [event], now: now, calendar: Calendar(identifier: .gregorian))
    #expect(agenda.next == event)
    #expect(agenda.days.count == 31)
    #expect(agenda.days.allSatisfy { $0.events.isEmpty })
}
