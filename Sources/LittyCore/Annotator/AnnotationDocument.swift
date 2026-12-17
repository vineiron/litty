import CoreGraphics
import Foundation

public struct AnnotationDocument: Sendable, Equatable {
    private struct Snapshot: Sendable, Equatable {
        var items: [AnnotationItem]
        var cropRect: CGRect?
    }

    public private(set) var items: [AnnotationItem] = []
    public private(set) var cropRect: CGRect?
    private var undoStack: [Snapshot] = []
    private var redoStack: [Snapshot] = []
    private let maxHistory: Int

    public init(items: [AnnotationItem] = [], cropRect: CGRect? = nil, maxHistory: Int = 100) {
        self.items = items
        self.cropRect = cropRect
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

    public func effectiveCropRect(imageSize: CGSize) -> CGRect {
        let full = CGRect(origin: .zero, size: imageSize)
        guard let cropRect else { return full }
        let clamped = cropRect.standardized.intersection(full).integral
        guard clamped.width >= 16, clamped.height >= 16 else { return full }
        return clamped
    }

    public func hitTestIndex(at point: CGPoint, tolerance: CGFloat = 14.0) -> Int? {
        for index in stride(from: items.count - 1, through: 0, by: -1) {
            if items[index].hitTest(point, tolerance: tolerance) {
                return index
            }
        }
        return nil
    }

    public mutating func setCropRect(_ newCropRect: CGRect?) {
        let normalized = newCropRect?.standardized.integral
        guard normalized != cropRect else { return }
        pushUndoSnapshot()
        cropRect = normalized
        redoStack.removeAll()
    }

    public mutating func append(_ item: AnnotationItem) {
        pushUndoSnapshot()
        items.append(item)
        redoStack.removeAll()
    }

    public mutating func replace(at index: Int, with newItem: AnnotationItem) {
        guard items.indices.contains(index), items[index] != newItem else { return }
        pushUndoSnapshot()
        items[index] = newItem
        redoStack.removeAll()
    }

    public mutating func replaceWithoutUndo(at index: Int, with newItem: AnnotationItem) {
        guard items.indices.contains(index) else { return }
        items[index] = newItem
    }

    public mutating func commitUndoSnapshot(_ previousItems: [AnnotationItem]) {
        guard previousItems != items else { return }
        undoStack.append(Snapshot(items: previousItems, cropRect: cropRect))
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
        redoStack.append(Snapshot(items: items, cropRect: cropRect))
        items = previous.items
        cropRect = previous.cropRect
        return true
    }

    @discardableResult
    public mutating func redo() -> Bool {
        guard let next = redoStack.popLast() else { return false }
        undoStack.append(Snapshot(items: items, cropRect: cropRect))
        items = next.items
        cropRect = next.cropRect
        return true
    }

    public mutating func clearAll() {
        guard !items.isEmpty || cropRect != nil else { return }
        pushUndoSnapshot()
        items.removeAll()
        cropRect = nil
        redoStack.removeAll()
    }

    private mutating func pushUndoSnapshot() {
        undoStack.append(Snapshot(items: items, cropRect: cropRect))
        if undoStack.count > maxHistory {
            undoStack.removeFirst(undoStack.count - maxHistory)
        }
    }
}
