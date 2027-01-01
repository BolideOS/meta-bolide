import QtQuick 2.9
import QtTest 1.1
import "AlarmDays.js" as AlarmDays

// test-alarm-backdrop.sh runs this next to the patched alarm app.
TestCase {
    name: "AlarmDays"

    // Thursday 2026-12-31 22:30.
    readonly property date thu: new Date(2026, 11, 31, 22, 30)

    function test_next_ring_data() {
        return [
            { tag: "once, still ahead", hour: 22, minute: 46, days: "", offset: 0 },
            { tag: "once, this very minute", hour: 22, minute: 30, days: "", offset: 1 },
            { tag: "Thursday, still ahead", hour: 22, minute: 46, days: "T", offset: 0 },
            { tag: "Thursday, already rung", hour: 6, minute: 0, days: "T", offset: 7 },
            { tag: "Tuesday and Sunday", hour: 22, minute: 46, days: "tS", offset: 3 },
            { tag: "Saturday", hour: 6, minute: 0, days: "s", offset: 2 },
            { tag: "weekdays, over New Year", hour: 6, minute: 0, days: "mtwTf", offset: 1 }
        ]
    }

    function test_next_ring(d) {
        compare(AlarmDays.daysUntilRing(thu, d.hour, d.minute, d.days), d.offset)
    }
}
