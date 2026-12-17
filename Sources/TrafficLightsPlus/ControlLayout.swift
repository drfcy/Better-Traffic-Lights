import CoreGraphics
import Foundation

struct ControlLayout {
    static let defaultSize = 18.0
    static let defaultSpacingAdjustment = 0.0
    static let sizeRange = 18.0...33.0
    static let spacingAdjustmentRange = -8.0...15.0
    static let activationPadding: CGFloat = 6
    // Artwork is inset by 1 pt on each side, so a frame as wide as the center
    // spacing leaves a 2 pt visible gap between the colored circles.
    static let automaticButtonFrameGap: CGFloat = 0

    static func nativeControlFrame(
        _ reportedFrame: CGRect,
        windowFrame: CGRect,
        bundleIdentifier: String?,
        isFullScreen: Bool,
        windowTitle: String? = nil
    ) -> CGRect {
        // MailMaster reports 12 × 14 pt AX frames whose centers sit above
        // and to the left of the visible traffic lights (20 pt spacing).
        if bundleIdentifier == "com.netease.macmail", !isFullScreen,
           abs(reportedFrame.width - 12) < 0.5,
           abs(reportedFrame.height - 14) < 0.5,
           windowFrame.contains(reportedFrame) {
            let offset = reportedFrame.midX - windowFrame.minX
            let index = Int(round((offset - 16) / 20))
            if (0...2).contains(index), abs(offset - CGFloat(16 + index * 20)) < 1,
               abs(reportedFrame.midY - windowFrame.minY - 14) < 1 {
                // The main window draws its lights differently from the compose window.
                if windowTitle == "网易邮箱大师" {
                    return reportedFrame.offsetBy(dx: CGFloat(index - 3), dy: -1)
                }
                return reportedFrame.offsetBy(dx: CGFloat(4 + index), dy: 4)
            }
        }
        // NetEase Music 3.0.x can report its traffic lights one 28 pt title bar
        // above the window, including after a relaunch. Only correct that
        // out-of-window geometry; later, valid AX updates must not move twice.
        guard bundleIdentifier == "com.netease.163music", !isFullScreen,
              reportedFrame.width > 0, reportedFrame.height > 0,
              reportedFrame.maxY <= windowFrame.minY else { return reportedFrame }
        let corrected = reportedFrame.offsetBy(dx: 0, dy: 28)
        guard windowFrame.contains(corrected) else { return reportedFrame }
        return corrected
    }

    static func effectiveSize(preferred: Double) -> CGFloat {
        guard preferred.isFinite else { return CGFloat(defaultSize) }
        return CGFloat(min(max(preferred, sizeRange.lowerBound), sizeRange.upperBound))
    }

    static func effectiveSpacingAdjustment(preferred: Double) -> CGFloat {
        guard preferred.isFinite else { return CGFloat(defaultSpacingAdjustment) }
        return CGFloat(min(
            max(preferred, spacingAdjustmentRange.lowerBound),
            spacingAdjustmentRange.upperBound
        ))
    }

    static func minimumCenterSpacing(centers: [WindowAction: CGPoint]) -> CGFloat? {
        let ordered = displayOrder(for: .macOS).enumerated().compactMap { index, action -> (Int, CGPoint)? in
            guard let center = centers[action] else { return nil }
            return (index, center)
        }
        let spacings = zip(ordered, ordered.dropFirst()).compactMap { left, right -> CGFloat? in
            let steps = CGFloat(right.0 - left.0)
            let spacing = abs(right.1.x - left.1.x) / steps
            return spacing.isFinite && spacing > 0 ? spacing : nil
        }
        return spacings.min()
    }

    static func adaptiveSize(centerSpacing: CGFloat?, preferred: Double) -> CGFloat {
        let preferredSize = effectiveSize(preferred: preferred)
        guard let centerSpacing, centerSpacing.isFinite, centerSpacing > 0 else { return preferredSize }
        let adjustment = preferredSize - CGFloat(defaultSize)
        return min(
            CGFloat(sizeRange.upperBound),
            max(12, centerSpacing - automaticButtonFrameGap + adjustment)
        )
    }

    static func centerByAdjustingSystemSpacing(
        _ nativeCenter: CGPoint,
        action: WindowAction,
        adjustment: CGFloat
    ) -> CGPoint {
        let index = displayOrder(for: .macOS).firstIndex(of: action) ?? 0
        return CGPoint(
            x: nativeCenter.x + CGFloat(index) * adjustment,
            y: nativeCenter.y
        )
    }

    static func frameCentered(on nativeFrame: CGRect, controlSize: CGFloat) -> CGRect {
        CGRect(
            x: nativeFrame.midX - controlSize / 2,
            y: nativeFrame.midY - controlSize / 2,
            width: controlSize,
            height: controlSize
        )
    }

    static func frames(
        style: ControlStyle,
        controlSize: CGFloat,
        windowOrigin: CGPoint,
        windowSize: CGSize
    ) -> [WindowAction: CGRect] {
        let buttonWidth = controlSize
        let gap: CGFloat = style == .macOS ? 8 : 0
        let topInset: CGFloat = style == .edgeSquares ? 0 : 4
        let left: CGFloat

        switch style {
        case .macOS:
            left = windowOrigin.x + 12
        case .edgeSquares:
            left = windowOrigin.x
        }

        return Dictionary(uniqueKeysWithValues: displayOrder(for: style).enumerated().map { index, action in
            let spacing = buttonWidth + gap
            let frame = CGRect(
                x: left + CGFloat(index) * spacing,
                y: windowOrigin.y + topInset,
                width: buttonWidth,
                height: controlSize
            )
            return (action, frame)
        })
    }

    static func displayOrder(for style: ControlStyle) -> [WindowAction] {
        [.close, .minimize, .zoom]
    }

    static func unobscuredActions(
        controlFrames: [WindowAction: CGRect],
        coveringFrames: [CGRect]
    ) -> Set<WindowAction> {
        Set(controlFrames.compactMap { action, frame in
            coveringFrames.contains(where: { $0.intersects(frame) }) ? nil : action
        })
    }

    static func activationRegion(
        controlFrames: [WindowAction: CGRect],
        actions: Set<WindowAction>,
        padding: CGFloat = activationPadding
    ) -> CGRect? {
        let frames = actions.compactMap { controlFrames[$0] }
        guard var region = frames.first else { return nil }
        for frame in frames.dropFirst() { region = region.union(frame) }
        return region.insetBy(dx: -padding, dy: -padding)
    }

    static func interpolatedFrame(from start: CGRect, to end: CGRect, progress: CGFloat) -> CGRect {
        let progress = min(max(progress, 0), 1)
        return CGRect(
            x: start.minX + (end.minX - start.minX) * progress,
            y: start.minY + (end.minY - start.minY) * progress,
            width: start.width + (end.width - start.width) * progress,
            height: start.height + (end.height - start.height) * progress
        )
    }

    static func frameScaledAroundCenter(_ frame: CGRect, progress: CGFloat) -> CGRect {
        let progress = min(max(progress, 0), 1)
        let size = CGSize(width: frame.width * progress, height: frame.height * progress)
        return CGRect(
            x: frame.midX - size.width / 2,
            y: frame.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
    }

    static func frameMagnifiedAroundCenter(_ frame: CGRect, scale: CGFloat) -> CGRect {
        let scale = max(scale.isFinite ? scale : 1, 0)
        let size = CGSize(width: frame.width * scale, height: frame.height * scale)
        return CGRect(
            x: frame.midX - size.width / 2,
            y: frame.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
    }

    static func nextPresentationProgress(
        current: CGFloat,
        elapsed: TimeInterval,
        expanding: Bool,
        duration: TimeInterval
    ) -> CGFloat {
        guard duration > 0 else { return expanding ? 1 : 0 }
        let delta = CGFloat(max(elapsed, 0) / duration)
        return expanding ? min(1, current + delta) : max(0, current - delta)
    }

    static func nearestAction(
        to point: CGPoint,
        controlFrames: [WindowAction: CGRect],
        actions: Set<WindowAction>,
        currentAction: WindowAction?,
        hysteresis: CGFloat = 4
    ) -> WindowAction? {
        let orderedActions = displayOrder(for: .macOS).filter { actions.contains($0) }
        let scored = orderedActions.compactMap { action -> (WindowAction, CGFloat, Bool)? in
            guard let frame = controlFrames[action] else { return nil }
            let distance = hypot(point.x - frame.midX, point.y - frame.midY)
            return (action, distance, frame.contains(point))
        }
        guard !scored.isEmpty else { return nil }

        let directHits = scored.filter(\.2)
        if let nearestDirectHit = directHits.min(by: { $0.1 < $1.1 }) {
            guard let currentAction,
                  currentAction != nearestDirectHit.0,
                  let currentHit = directHits.first(where: { $0.0 == currentAction }) else {
                return nearestDirectHit.0
            }
            return nearestDirectHit.1 + hysteresis < currentHit.1
                ? nearestDirectHit.0
                : currentAction
        }

        guard let nearest = scored.min(by: { $0.1 < $1.1 }) else { return nil }
        guard let currentAction,
              currentAction != nearest.0,
              let current = scored.first(where: { $0.0 == currentAction }) else {
            return nearest.0
        }
        return nearest.1 + hysteresis < current.1 ? nearest.0 : currentAction
    }

    static func revealActions(
        mode: HiddenTrafficLightRevealMode,
        pointer: CGPoint,
        controlFrames: [WindowAction: CGRect],
        actions: Set<WindowAction>,
        currentAction: WindowAction?
    ) -> Set<WindowAction> {
        switch mode {
        case .group:
            return actions
        case .nearest:
            return nearestAction(
                to: pointer,
                controlFrames: controlFrames,
                actions: actions,
                currentAction: currentAction
            ).map { Set([$0]) } ?? []
        }
    }

}
