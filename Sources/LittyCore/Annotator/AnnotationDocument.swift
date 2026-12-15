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

    public mutating func append(_ item: AnnotationItem) {
        pushUndoSnapshot()
        items.append(item)
        redoStack.removeAll()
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
