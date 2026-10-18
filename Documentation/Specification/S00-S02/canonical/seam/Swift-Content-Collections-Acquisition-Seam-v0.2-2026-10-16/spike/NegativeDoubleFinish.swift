import Foundation
struct Source: ~Copyable {
  var count: Int
  consuming func finish() -> Int { count }
}
func bad() -> Int {
  let s = Source(count: 5)
  let a = s.finish()
  let b = s.finish() // Must fail: consumed value reused
  return a+b
}
