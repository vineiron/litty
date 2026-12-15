import CoreGraphics
import Foundation

/// Immutable-snapshot Undo/Redo stack for screenshot annotations.
/// Copy-on-write value arrays make undo/redo trivial, leak-free, and 100% deterministic.
public struct AnnotationDocument: Sendable, Equatable {
    public private(set) var items: [AnnotationItem] = []
    private var undoStack: [[AnnotationItem]] = []
    private var redoStack: [[AnnotationItem]] = []
    private let maxHistory: Int

    public init(items: [AnnotationItem] = [], maxHistory: Int = 100) {
        self.items = items
        self.maxHistory = maxHistory
    }

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }

    public var blurRegions: [(rect: CGRect, radius: CGFloat)] {
        items.compactMap { item in
            if case let .blur(rect, radius) = item {
                return (rect, radius)
            }
            return nil
        }
    }

    /// Topmost item index hitting `point` (searches back-to-front in reverse so top drawn item wins).
    public func hitTestIndex(at point: CGPoint, tolerance: CGFloat = 14.0) -> Int? {
        for index in stride(from: items.count - 1, through: 0, by: -1) {
            if items[index].hitTest(point, tolerance: tolerance) {
                return index
            }
        }
        return nil
    }

    public mutating func append(_ item: AnnotationItem) {
        pushUndoSnapshot()
        items.append(item)
        redoStack.removeAll()
    }

    /// Replaces the item at `index` with a single Undo checkpoint (used for recolor, re-weight, or committed drag).
    public mutating func replace(at index: Int, with newItem: AnnotationItem) {
        guard items.indices.contains(index), items[index] != newItem else { return }
        pushUndoSnapshot()
        items[index] = newItem
        redoStack.removeAll()
    }

    /// Live preview replacement without pushing an Undo snapshot (call `commitSnapshot(_:)` once on mouseUp).
    public mutating func replaceWithoutUndo(at index: Int, with newItem: AnnotationItem) {
        guard items.indices.contains(index) else { return }
        items[index] = newItem
    }

    /// Commits a previously captured snapshot to the undo stack (e.g., at the end of a live drag).
    public mutating func commitUndoSnapshot(_ previousItems: [AnnotationItem]) {
        guard previousItems != items else { return }
        undoStack.append(previousItems)
        if undoStack.count > maxHistory {
            undoStack.removeFirst(undoStack.count - maxHistory)
        }
        redoStack.removeAll()
    }

    @discardableResult
    public mutating func remove(at index: Int) -> AnnotationItem? {
        guard items.indices.contains(index) else { return nil }
        pushUndoSnapshot()
        let removed = items.remove(at: index)
        redoStack.removeAll()
        return removed
    }

    @discardableResult
    public mutating func undo() -> Bool {
        guard let previous = undoStack.popLast() else { return false }
        redoStack.append(items)
        items = previous
        return true
    }

    @discardableResult
    public mutating func redo() -> Bool {
        guard let next = redoStack.popLast() else { return false }
        undoStack.append(items)
        items = next
        return true
    }

    public mutating func clearAll() {
        guard !items.isEmpty else { return }
        pushUndoSnapshot()
        items.removeAll()
        redoStack.removeAll()
    }

    private mutating func pushUndoSnapshot() {
        undoStack.append(items)
        if undoStack.count > maxHistory {
            undoStack.removeFirst(undoStack.count - maxHistory)
        }
    }
}
