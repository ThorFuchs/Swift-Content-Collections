/// A typed source coordinate. A locator is data, never a source grant or
/// evidence that a source was observed. This initial profile represents only
/// the logical root of a single document and does not invent a byte range.
public struct ContentSourceRecordLocator: Sendable, Hashable {
    public enum Precision: String, Sendable, Hashable { case exactLogical }
    public enum Coordinate: Sendable, Hashable { case documentRoot }
    public let precision: Precision
    public let coordinate: Coordinate
    private init(precision: Precision, coordinate: Coordinate) {
        self.precision = precision; self.coordinate = coordinate
    }
    /// Logical root coordinate only; this does not authorize or certify a read.
    public static var documentRoot: Self { .init(precision:.exactLogical,coordinate:.documentRoot) }
}
