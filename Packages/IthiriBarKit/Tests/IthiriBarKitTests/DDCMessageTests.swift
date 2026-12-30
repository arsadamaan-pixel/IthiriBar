import Testing
@testable import IthiriBarKit

@Test func ddcPacketsAndReply() {
    #expect(DDCMessage.read() == [0x82, 0x01, 0x10, 0xfd])
    #expect(DDCMessage.write(50) == [0x84, 0x03, 0x10, 0, 50, 0x9a])
    var reply: [UInt8] = [0x6e, 0x88, 0x02, 0, 0x10, 0, 0, 100, 0, 50]
    reply.append(reply.reduce(0x50, ^))
    #expect(DDCMessage.parse(reply)?.current == 50)
    #expect(DDCMessage.parse(reply)?.maximum == 100)
    reply[2] = 3
    #expect(DDCMessage.parse(reply) == nil)
    reply[10] = reply.dropLast().reduce(0x50, ^)
    #expect(DDCMessage.parse(reply) == nil)
    reply[2] = 2
    reply[7] = 0
    reply[10] = reply.dropLast().reduce(0x50, ^)
    #expect(DDCMessage.parse(reply) == nil)
}
