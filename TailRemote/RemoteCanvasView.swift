import Combine
import CoreGraphics
import RoyalVNCKit
import SwiftUI
import UIKit

struct RemoteClickFeedback {
    let point: CGPoint
    let button: VNCMouseButton
    let count: Int
}

@MainActor
protocol RemoteCanvasInput: AnyObject {
    var cursorPoint: CGPoint { get }
    var clickFeedback: PassthroughSubject<RemoteClickFeedback, Never> { get }
    func movePointer(to point: CGPoint)
    func movePointer(viewDelta: CGPoint, viewSize: CGSize, zoomScale: CGFloat)
    func mouseDown(_ button: VNCMouseButton)
    func mouseUp(_ button: VNCMouseButton)
    func click(_ button: VNCMouseButton, count: Int)
    func scroll(_ wheel: VNCMouseWheel, steps: UInt32)
}

struct RemoteCanvasView: UIViewRepresentable {
    @ObservedObject var session: VNCSession
    let directTouch: Bool
    let fitID: Int
    let zoomID: Int
    let typing: Bool
    let hardwareEnabled: Bool

    func makeUIView(context: Context) -> RemoteCanvasUIView {
        let view = RemoteCanvasUIView(fitID: fitID, zoomID: zoomID)
        view.session = session
        view.onHardwareStroke = session.press
        return view
    }

    func updateUIView(_ view: RemoteCanvasUIView, context: Context) {
        view.session = session
        view.directTouch = directTouch
        view.hardwareEnabled = hardwareEnabled
        view.typing = typing
        view.fitID = fitID
        view.zoomID = zoomID
        view.update(
            image: session.framebufferImage,
            framebufferSize: session.framebufferSize,
            cursorPoint: session.cursorPoint
        )
    }
}

@MainActor
final class RemoteCanvasUIView: UIView, UIGestureRecognizerDelegate {
    var session: (any RemoteCanvasInput)? {
        didSet {
            guard oldValue !== session, !trackpadOnly else { return }
            clickFeedbackLayer.removeAllAnimations()
            clickFeedbackSubscription = session?.clickFeedback.sink { [weak self] click in
                self?.showClickFeedback(click)
            }
        }
    }

    var directTouch = false
    var trackpadOnly = false
    var onHardwareStroke: ((RemoteKeys) -> Void)?
    private let hardware = RemoteHardwareKeys()
    var hardwareEnabled = true {
        didSet {
            guard hardwareEnabled != oldValue else { return }
            if hardwareEnabled { requestHardwareFocus() }
            else {
                hardware.cancel()
                _ = resignFirstResponder()
            }
        }
    }
    private var automaticZoom = false
    private var manualTypingZoom = false
    private var lastBounds: CGSize = .zero
    var typing = false {
        didSet {
            guard oldValue != typing else { return }
            manualTypingZoom = false
            if typing { hardware.cancel() }
            else {
                if automaticZoom { resetZoom() }
                requestHardwareFocus()
            }
        }
    }
    var zoomID = 0 {
        didSet {
            guard oldValue != zoomID else { return }
            manualTypingZoom = typing
            automaticZoom = false
            centerOnCursor(scale: 2)
            layoutRemoteContent()
        }
    }
    var fitID = 0 {
        didSet {
            if oldValue != fitID {
                manualTypingZoom = typing
                resetZoom()
                layoutRemoteContent()
            }
        }
    }

    private func resetZoom() {
        zoomScale = 1
        panOffset = .zero
        automaticZoom = false
    }

    private func centerOnCursor(scale: CGFloat) {
        zoomScale = scale
        let base = RemoteGeometry.aspectFitRect(imageSize: framebufferSize, in: bounds)
        panOffset = RemoteGeometry.offsetCentering(cursorPoint, framebuffer: framebufferSize, base: base,
                                                   scale: scale, bounds: bounds)
    }

    private var heldButton: VNCMouseButton?
    private let imageLayer = CALayer()
    private let cursorLayer = CAShapeLayer()
    private let clickFeedbackLayer = CAShapeLayer()
    private var clickFeedbackSubscription: AnyCancellable?
    private var clickFeedbackPoint: CGPoint?
    private var framebufferSize: CGSize = .zero
    private var cursorPoint: CGPoint = .zero
    private var previousDragLocation: CGPoint?
    private(set) var zoomScale = RemoteGeometry.minimumZoomScale
    private var panOffset: CGPoint = .zero
    private var isPinching = false

    private var interactionViewport: CGRect {
        let horizontalInset = min(56, bounds.width * 0.15)
        let verticalInset = min(88, bounds.height * 0.15)
        return bounds.insetBy(dx: horizontalInset, dy: verticalInset)
    }

    init(frame: CGRect = .zero, fitID: Int = 0, zoomID: Int = 0) {
        // The parent outlives this canvas during a desktop resize. Seed its
        // counters without replaying commands issued to the previous canvas.
        self.fitID = fitID
        self.zoomID = zoomID
        super.init(frame: frame)
        backgroundColor = .black
        isMultipleTouchEnabled = true
        clipsToBounds = true
        accessibilityLabel = "Mac desktop"
        accessibilityIdentifier = "mac-desktop"
        addInteraction(UIPointerInteraction(delegate: self))

        imageLayer.contentsGravity = .resizeAspect
        imageLayer.magnificationFilter = .linear
        imageLayer.minificationFilter = .trilinear
        layer.addSublayer(imageLayer)

        clickFeedbackLayer.bounds = CGRect(x: 0, y: 0, width: 36, height: 36)
        clickFeedbackLayer.path = UIBezierPath(ovalIn: clickFeedbackLayer.bounds.insetBy(dx: 2, dy: 2)).cgPath
        clickFeedbackLayer.lineWidth = 2.5
        clickFeedbackLayer.opacity = 0
        clickFeedbackLayer.shadowColor = UIColor.black.cgColor
        clickFeedbackLayer.shadowOpacity = 0.6
        clickFeedbackLayer.shadowRadius = 2
        clickFeedbackLayer.shadowOffset = .zero
        layer.addSublayer(clickFeedbackLayer)

        cursorLayer.bounds = CGRect(x: 0, y: 0, width: 14, height: 14)
        cursorLayer.path = UIBezierPath(ovalIn: cursorLayer.bounds).cgPath
        cursorLayer.fillColor = UIColor.white.withAlphaComponent(0.88).cgColor
        cursorLayer.strokeColor = UIColor.black.withAlphaComponent(0.55).cgColor
        cursorLayer.lineWidth = 1.5
        cursorLayer.shadowColor = UIColor.black.cgColor
        cursorLayer.shadowOpacity = 0.45
        cursorLayer.shadowRadius = 3
        cursorLayer.shadowOffset = .zero
        layer.addSublayer(cursorLayer)

        installGestures()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layoutRemoteContent()
    }

    func update(image: CGImage?, framebufferSize: CGSize, cursorPoint: CGPoint) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        imageLayer.contents = image
        if self.framebufferSize != framebufferSize, self.framebufferSize != .zero {
            resetZoom()
            manualTypingZoom = false
        }
        self.framebufferSize = framebufferSize
        let externalMovement = self.cursorPoint != cursorPoint
        self.cursorPoint = cursorPoint
        if externalMovement && zoomScale > 1 { followCursor() }
        layoutRemoteContent()
    }

    private func layoutRemoteContent() {
        guard !trackpadOnly else {
            cursorLayer.isHidden = true
            return
        }
        // These layers follow live input and frames, not implicit CA animations.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let baseImageRect = RemoteGeometry.aspectFitRect(imageSize: framebufferSize, in: bounds)
        if bounds.size != lastBounds {
            lastBounds = bounds.size
            if typing, !manualTypingZoom, zoomScale == 1 || automaticZoom {
                let scale = RemoteGeometry.typingZoom(base: baseImageRect, bounds: bounds)
                automaticZoom = scale > 1
                centerOnCursor(scale: scale)
            } else if zoomScale > 1 {
                centerOnCursor(scale: zoomScale)
            }
        }
        panOffset = RemoteGeometry.clampedPanOffset(
            panOffset,
            baseRect: baseImageRect,
            viewportRect: interactionViewport,
            zoomScale: zoomScale
        )
        let imageRect = RemoteGeometry.zoomedRect(
            baseRect: baseImageRect,
            zoomScale: zoomScale,
            panOffset: panOffset
        )
        imageLayer.frame = imageRect

        guard framebufferSize.width > 0, framebufferSize.height > 0 else {
            cursorLayer.isHidden = true
            clickFeedbackLayer.removeAllAnimations()
            return
        }

        cursorLayer.isHidden = false
        let x = imageRect.minX + (cursorPoint.x / framebufferSize.width) * imageRect.width
        let y = imageRect.minY + (cursorPoint.y / framebufferSize.height) * imageRect.height
        cursorLayer.position = CGPoint(x: x, y: y)
        if let clickFeedbackPoint {
            // Anchor to the clicked desktop location, not the finger or a cursor
            // that may already have moved. Keep the ring the same size at any zoom.
            clickFeedbackLayer.position = CGPoint(
                x: imageRect.minX + (clickFeedbackPoint.x / framebufferSize.width) * imageRect.width,
                y: imageRect.minY + (clickFeedbackPoint.y / framebufferSize.height) * imageRect.height
            )
        }
    }

    private func showClickFeedback(_ click: RemoteClickFeedback) {
        guard framebufferSize.width > 0, framebufferSize.height > 0 else { return }
        clickFeedbackPoint = click.point
        layoutRemoteContent()

        let color = UIColor(click.button == .right ? AppTheme.connected : AppTheme.tailBlue)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clickFeedbackLayer.strokeColor = color.cgColor
        clickFeedbackLayer.fillColor = color.withAlphaComponent(0.12).cgColor
        CATransaction.commit()

        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1, 0.85, 0]
        fade.keyTimes = [0, 0.35, 1]
        let pulse = CAAnimationGroup()
        pulse.animations = [fade]
        pulse.duration = 0.42
        pulse.repeatCount = click.count > 1 ? 2 : 1
        pulse.timingFunction = CAMediaTimingFunction(name: .easeOut)

        if UIAccessibility.isReduceMotionEnabled {
            pulse.duration = 0.25
            pulse.repeatCount = 1
        } else {
            let expand = CABasicAnimation(keyPath: "transform.scale")
            expand.fromValue = 0.55
            expand.toValue = 1.65
            pulse.animations?.append(expand)
        }
        pulse.animations?.forEach { $0.duration = pulse.duration }
        // Replacing one local animation cannot delay input or accumulate layers.
        clickFeedbackLayer.add(pulse, forKey: "click")
    }

    private func installGestures() {
        let singleTap = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap))
        singleTap.numberOfTapsRequired = 1
        singleTap.numberOfTouchesRequired = 1

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap))
        doubleTap.numberOfTapsRequired = 2
        doubleTap.numberOfTouchesRequired = 1
        singleTap.require(toFail: doubleTap)

        let rightClick = UITapGestureRecognizer(target: self, action: #selector(handleRightClick))
        rightClick.numberOfTapsRequired = 1
        rightClick.numberOfTouchesRequired = 2

        let move = UIPanGestureRecognizer(target: self, action: #selector(handleMove))
        move.minimumNumberOfTouches = 1
        move.maximumNumberOfTouches = 1

        let drag = UILongPressGestureRecognizer(target: self, action: #selector(handleDrag))
        drag.minimumPressDuration = 0.45
        drag.allowableMovement = 6

        // A swipe must be free to start as soon as UIKit detects movement.
        // Waiting for the hold used to buffer a large delta and turn slow swipes
        // into mouse-down events. Only a stationary hold should start a drag.
        for tap in [singleTap, doubleTap] {
            tap.require(toFail: move)
            tap.require(toFail: drag)
        }

        let scroll = UIPanGestureRecognizer(target: self, action: #selector(handleScroll))
        scroll.minimumNumberOfTouches = 2
        scroll.maximumNumberOfTouches = 2

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch))
        pinch.delegate = self
        scroll.delegate = self

        let gestures: [UIGestureRecognizer] = [singleTap, doubleTap, rightClick, move, drag, scroll, pinch]
        gestures.forEach {
            $0.allowedTouchTypes = [UITouch.TouchType.direct, .pencil].map { NSNumber(value: $0.rawValue) }
            addGestureRecognizer($0)
        }

        let hover = UIHoverGestureRecognizer(target: self, action: #selector(handleHover))
        addGestureRecognizer(hover)
        let wheel = UIPanGestureRecognizer(target: self, action: #selector(handleWheel))
        wheel.allowedScrollTypesMask = .all
        wheel.allowedTouchTypes = []
        addGestureRecognizer(wheel)
    }

    @discardableResult
    private func position(_ location: CGPoint, clampEdges: Bool = false) -> Bool {
        guard !trackpadOnly, let session, let point = RemoteGeometry.desktopPoint(location, imageRect: imageLayer.frame,
                 framebuffer: framebufferSize, clampEdges: clampEdges) else { return false }
        session.movePointer(to: point)
        cursorPoint = session.cursorPoint
        layoutRemoteContent()
        return true
    }

    @objc private func handleHover(_ gesture: UIHoverGestureRecognizer) {
        guard gesture.state == .began || gesture.state == .changed, heldButton == nil else { return }
        position(gesture.location(in: self))
    }

    @objc private func handleWheel(_ gesture: UIPanGestureRecognizer) {
        guard gesture.state == .began || gesture.state == .changed else { return }
        let delta = gesture.translation(in: self)
        guard abs(delta.y) >= 8 else { return }
        session?.scroll(delta.y < 0 ? .down : .up, steps: UInt32(min(abs(delta.y) / 8, 8)))
        gesture.setTranslation(.zero, in: self)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let pointer = touches.first(where: { $0.type == .indirectPointer }) else {
            super.touchesBegan(touches, with: event)
            return
        }
        guard heldButton == nil, position(pointer.location(in: self)) else { return }
        let button: VNCMouseButton = event?.buttonMask.contains(.secondary) == true ? .right : .left
        heldButton = button
        session?.mouseDown(button)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard heldButton != nil, let pointer = touches.first(where: { $0.type == .indirectPointer }) else {
            super.touchesMoved(touches, with: event)
            return
        }
        position(pointer.location(in: self), clampEdges: true)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let pointer = touches.first(where: { $0.type == .indirectPointer }) else {
            super.touchesEnded(touches, with: event)
            return
        }
        if heldButton != nil { position(pointer.location(in: self), clampEdges: true) }
        releasePointer()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        releasePointer()
        super.touchesCancelled(touches, with: event)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            hardware.cancel()
            releasePointer()
            if previousDragLocation != nil { session?.mouseUp(.left); previousDragLocation = nil }
        } else {
            requestHardwareFocus()
        }
    }

    override var canBecomeFirstResponder: Bool {
        hardwareEnabled && !trackpadOnly && !typing && onHardwareStroke != nil
    }

    override func resignFirstResponder() -> Bool {
        hardware.cancel()
        return super.resignFirstResponder()
    }

    private func requestHardwareFocus() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.window != nil, self.canBecomeFirstResponder else { return }
            self.becomeFirstResponder()
        }
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var local = Set<UIPress>()
        for press in presses {
            guard canBecomeFirstResponder, let onHardwareStroke, let key = press.key,
                  hardware.begin(key, includeText: true, send: onHardwareStroke) else {
                local.insert(press)
                continue
            }
        }
        if !local.isEmpty { super.pressesBegan(local, with: event) }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let local = hardware.unhandled(presses)
        if !local.isEmpty { super.pressesEnded(local, with: event) }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let local = hardware.unhandled(presses)
        if !local.isEmpty { super.pressesCancelled(local, with: event) }
    }

    private func releasePointer() {
        if let heldButton { session?.mouseUp(heldButton) }
        heldButton = nil
    }

    @objc private func handleSingleTap(_ gesture: UITapGestureRecognizer) {
        guard !directTouch || position(gesture.location(in: self)) else { return }
        session?.click(.left, count: 1)
    }

    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        guard !directTouch || position(gesture.location(in: self)) else { return }
        session?.click(.left, count: 2)
    }

    @objc private func handleRightClick(_ gesture: UITapGestureRecognizer) {
        guard !directTouch || position(gesture.location(in: self)) else { return }
        session?.click(.right, count: 1)
    }

    @objc private func handleMove(_ gesture: UIPanGestureRecognizer) {
        guard gesture.state == .began || gesture.state == .changed else { return }
        let translation = gesture.translation(in: self)
        gesture.setTranslation(.zero, in: self)
        if directTouch { position(gesture.location(in: self)) }
        else { moveRemotePointer(by: translation) }
    }

    @objc private func handleDrag(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began:
            guard !directTouch || position(gesture.location(in: self)) else { return }
            previousDragLocation = gesture.location(in: self)
            session?.mouseDown(.left)
        case .changed:
            let location = gesture.location(in: self)
            guard previousDragLocation != nil else { return }
            if directTouch {
                position(location, clampEdges: true)
            } else if let previousDragLocation {
                moveRemotePointer(
                    by: CGPoint(
                        x: location.x - previousDragLocation.x,
                        y: location.y - previousDragLocation.y
                    )
                )
            }
            previousDragLocation = location
        case .ended, .cancelled, .failed:
            if previousDragLocation != nil {
                if directTouch && gesture.state == .ended {
                    position(gesture.location(in: self), clampEdges: true)
                }
                session?.mouseUp(.left)
            }
            previousDragLocation = nil
        default:
            break
        }
    }

    @objc private func handleScroll(_ gesture: UIPanGestureRecognizer) {
        guard gesture.state == .began || gesture.state == .changed else { return }
        let translation = gesture.translation(in: self)

        if isPinching {
            gesture.setTranslation(.zero, in: self)
            return
        }

        if zoomScale > RemoteGeometry.minimumZoomScale {
            let baseImageRect = RemoteGeometry.aspectFitRect(imageSize: framebufferSize, in: bounds)
            panOffset = RemoteGeometry.clampedPanOffset(
                CGPoint(x: panOffset.x + translation.x, y: panOffset.y + translation.y),
                baseRect: baseImageRect,
                viewportRect: interactionViewport,
                zoomScale: zoomScale
            )
            gesture.setTranslation(.zero, in: self)
            layoutRemoteContent()
            return
        }

        guard abs(translation.y) >= 10 else { return }
        if directTouch { position(gesture.location(in: self), clampEdges: true) }
        let wheel: VNCMouseWheel = translation.y < 0 ? .down : .up
        let steps = UInt32(min(max(Int(abs(translation.y) / 10), 1), 6))
        session?.scroll(wheel, steps: steps)
        gesture.setTranslation(.zero, in: self)
    }

    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        guard !trackpadOnly else { return }
        switch gesture.state {
        case .began:
            manualTypingZoom = typing
            automaticZoom = false
            isPinching = true
        case .changed:
            let oldScale = zoomScale
            let newScale = RemoteGeometry.clampedZoomScale(oldScale * gesture.scale)
            let baseImageRect = RemoteGeometry.aspectFitRect(imageSize: framebufferSize, in: bounds)

            panOffset = RemoteGeometry.panOffsetKeepingFocalPointStable(
                currentOffset: panOffset,
                focalPoint: gesture.location(in: self),
                baseCenter: CGPoint(x: baseImageRect.midX, y: baseImageRect.midY),
                oldScale: oldScale,
                newScale: newScale
            )
            zoomScale = newScale
            panOffset = RemoteGeometry.clampedPanOffset(
                panOffset,
                baseRect: baseImageRect,
                viewportRect: interactionViewport,
                zoomScale: zoomScale
            )
            gesture.scale = 1
            layoutRemoteContent()
        case .ended, .cancelled, .failed:
            isPinching = false
            if zoomScale < 1.05 {
                zoomScale = RemoteGeometry.minimumZoomScale
                panOffset = .zero
                layoutRemoteContent()
            }
        default:
            break
        }
    }

    private func moveRemotePointer(by delta: CGPoint) {
        guard let session else { return }
        let baseImageRect = RemoteGeometry.aspectFitRect(imageSize: framebufferSize, in: bounds)
        session.movePointer(viewDelta: delta, viewSize: baseImageRect.size, zoomScale: zoomScale)
        cursorPoint = session.cursorPoint

        if zoomScale > 1 { followCursor() }
        layoutRemoteContent()
    }

    private func followCursor() {
        guard framebufferSize.width > 0, framebufferSize.height > 0 else { return }
        panOffset = RemoteGeometry.panOffsetFollowingCursor(
            normalizedCursorPoint: CGPoint(x: cursorPoint.x / framebufferSize.width,
                                           y: cursorPoint.y / framebufferSize.height),
            currentOffset: panOffset,
            baseRect: RemoteGeometry.aspectFitRect(imageSize: framebufferSize, in: bounds),
            viewportRect: interactionViewport,
            zoomScale: zoomScale
        )
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        let pair = [gestureRecognizer, otherGestureRecognizer]
        return pair.contains { $0 is UIPinchGestureRecognizer }
            && pair.contains { $0 is UIPanGestureRecognizer }
    }
}

extension RemoteCanvasUIView: UIPointerInteractionDelegate {
    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        trackpadOnly ? nil : .hidden()
    }
}
