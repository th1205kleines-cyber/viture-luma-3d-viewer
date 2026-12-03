import Foundation

public struct LayoutParameters: Equatable, Sendable {
    public var canvas: LSize
    public var source: LSize
    public var mode: StereoMode
    public var swapEyes: Bool
    public var convergence: Double
    public var zoom: Double

    public init(
        canvas: LSize,
        source: LSize,
        mode: StereoMode,
        swapEyes: Bool = false,
        convergence: Double = 0,
        zoom: Double = 1
    ) {
        self.canvas = canvas
        self.source = source
        self.mode = mode
        self.swapEyes = swapEyes
        self.convergence = convergence
        self.zoom = zoom
    }
}

public struct EyeFrame: Equatable, Sendable {
    /// Eye viewport in full-canvas coordinates. Left and right tile the canvas exactly.
    public var viewport: LRect
    /// Normalized crop of the source image, after a possible left/right swap.
    public var crop: LRect
    /// Frame of the *entire* source in eye-local points. The eye view clips this.
    /// `videoGravity = .resize` (or a stretched image) maps the source onto this rect,
    /// which also unsqueezes half-SBS and half over/under.
    public var mediaFrame: LRect

    public init(viewport: LRect, crop: LRect, mediaFrame: LRect) {
        self.viewport = viewport
        self.crop = crop
        self.mediaFrame = mediaFrame
    }
}

public struct StereoFrame: Equatable, Sendable {
    public var left: EyeFrame
    public var right: EyeFrame

    public init(left: EyeFrame, right: EyeFrame) {
        self.left = left
        self.right = right
    }
}

public enum FrameLayout {
    public static func split(canvas: LSize) -> (left: LRect, right: LRect) {
        let leftWidth = (canvas.width / 2).rounded(.down)
        let rightWidth = canvas.width - leftWidth
        return (
            LRect(x: 0, y: 0, width: leftWidth, height: canvas.height),
            LRect(x: leftWidth, y: 0, width: rightWidth, height: canvas.height)
        )
    }

    public static func sourceCrops(mode: StereoMode) -> (left: LRect, right: LRect) {
        switch mode {
        case .fullSBS, .halfSBS:
            return (
                LRect(x: 0, y: 0, width: 0.5, height: 1),
                LRect(x: 0.5, y: 0, width: 0.5, height: 1)
            )
        case .overUnder, .fullOverUnder:
            return (
                LRect(x: 0, y: 0, width: 1, height: 0.5),
                LRect(x: 0, y: 0.5, width: 1, height: 0.5)
            )
        case .mono:
            let full = LRect(x: 0, y: 0, width: 1, height: 1)
            return (full, full)
        }
    }

    /// Display aspect of one eye after unsqueezing packed frames.
    public static func contentAspect(mode: StereoMode, source: LSize) -> Double {
        guard source.width > 0, source.height > 0 else { return 16.0 / 9.0 }
        let aspect: Double
        switch mode {
        case .fullSBS:
            aspect = (source.width / 2) / source.height
        case .halfSBS, .overUnder, .mono:
            aspect = source.width / source.height
        case .fullOverUnder:
            aspect = source.width / (source.height / 2)
        }
        if aspect.isFinite, aspect > 0 { return aspect }
        return 16.0 / 9.0
    }

    public static func aspectFit(contentAspect: Double, viewport: LSize) -> LRect {
        guard contentAspect > 0, viewport.width > 0, viewport.height > 0 else {
            return LRect(x: 0, y: 0, width: max(0, viewport.width), height: max(0, viewport.height))
        }
        let viewportAspect = viewport.width / viewport.height
        if contentAspect > viewportAspect {
            let width = viewport.width
            let height = width / contentAspect
            return LRect(x: 0, y: (viewport.height - height) / 2, width: width, height: height)
        }
        let height = viewport.height
        let width = height * contentAspect
        return LRect(x: (viewport.width - width) / 2, y: 0, width: width, height: height)
    }

    public static func scaled(_ rect: LRect, aroundX: Double, aroundY: Double, factor: Double) -> LRect {
        LRect(
            x: aroundX - (aroundX - rect.x) * factor,
            y: aroundY - (aroundY - rect.y) * factor,
            width: rect.width * factor,
            height: rect.height * factor
        )
    }

    /// Zoom relative to aspect-fit that covers the eye. 1 means the fit already covers.
    public static func coverZoom(contentAspect: Double, viewport: LSize) -> Double {
        guard contentAspect > 0, viewport.width > 0, viewport.height > 0 else { return 1 }
        let viewportAspect = viewport.width / viewport.height
        let lower = min(contentAspect, viewportAspect)
        guard lower > 0 else { return 1 }
        let factor = max(contentAspect, viewportAspect) / lower
        return clamped(factor, min: ViewerTuning.minZoom, max: ViewerTuning.maxZoom)
    }

    public static func mediaFrame(dest: LRect, crop: LRect) -> LRect {
        guard crop.width > 0, crop.height > 0 else { return dest }
        let width = dest.width / crop.width
        let height = dest.height / crop.height
        return LRect(
            x: dest.x - crop.x * width,
            y: dest.y - crop.y * height,
            width: width,
            height: height
        )
    }

    public static func make(_ parameters: LayoutParameters) -> StereoFrame {
        let viewports = split(canvas: parameters.canvas)
        var crops = sourceCrops(mode: parameters.mode)
        if parameters.swapEyes {
            swap(&crops.left, &crops.right)
        }
        let zoom = clamped(parameters.zoom, min: ViewerTuning.minZoom, max: ViewerTuning.maxZoom)
        let convergence = clamped(parameters.convergence, min: ViewerTuning.minConvergence, max: ViewerTuning.maxConvergence)
        let aspect = contentAspect(mode: parameters.mode, source: parameters.source)
        let left = eyeFrame(
            viewport: viewports.left,
            crop: crops.left,
            aspect: aspect,
            zoom: zoom,
            convergenceShift: -convergence * viewports.left.width * ViewerTuning.maxConvergenceShift
        )
        let right = eyeFrame(
            viewport: viewports.right,
            crop: crops.right,
            aspect: aspect,
            zoom: zoom,
            convergenceShift: convergence * viewports.right.width * ViewerTuning.maxConvergenceShift
        )
        return StereoFrame(left: left, right: right)
    }

    private static func eyeFrame(
        viewport: LRect,
        crop: LRect,
        aspect: Double,
        zoom: Double,
        convergenceShift: Double
    ) -> EyeFrame {
        let localViewport = LSize(width: viewport.width, height: viewport.height)
        var dest = aspectFit(contentAspect: aspect, viewport: localViewport)
        dest = scaled(dest, aroundX: viewport.width / 2, aroundY: viewport.height / 2, factor: zoom)
        dest.x += convergenceShift
        let frame = mediaFrame(dest: dest, crop: crop)
        return EyeFrame(viewport: viewport, crop: crop, mediaFrame: frame)
    }
}
