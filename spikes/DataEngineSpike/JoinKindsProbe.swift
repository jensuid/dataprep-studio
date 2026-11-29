// Separate probe: does joined(kind: .right / .full) work or trap?
// Run in its own process so a trap does not kill the main spike.
import Foundation
import TabularData

let kindName = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "right"
let kind: JoinKind
switch kindName {
case "right": kind = .right
case "full": kind = .full
default: kind = .inner
}

var opts = CSVReadingOptions()
opts.hasHeaderRow = true

var l = DataFrame()
l.append(column: Column<String>(name: "a", contents: ["x", "y"]))
l.append(column: Column<Int>(name: "v", contents: [1, 2]))
var r = DataFrame()
r.append(column: Column<String>(name: "b", contents: ["x", "z"]))
r.append(column: Column<Int>(name: "w", contents: [10, 20]))

let j = l.joined(r, on: (left: "a", right: "b"), kind: kind)
print("kind=\(kindName): \(j.shape.rows) rows × \(j.shape.columns) cols → OK")
for row in j.rows {
    print("  ", (row["a"] as? String ?? "nil"), "|", (row["v"] as? Int ?? -1), "|", (row["b"] as? String ?? "nil"), "|", (row["w"] as? Int ?? -1))
}
