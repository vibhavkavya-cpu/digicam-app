import UIKit
import MetalKit
import CoreImage

/// Shows filtered camera frames. A Metal-backed view draws each CIImage with
/// the shared Core Image context, aspect-filled into the view bounds.
final class PreviewView: UIView, MTKViewDelegate {
    private let metalView = MTKView()
    private let commandQueue: MTLCommandQueue
    private let ciContext: CIContext
    private let colorSpace = CGColorSpaceCreateDeviceRGB()

    private var latestImage: CIImage?
    private let lock = NSLock()

    override init(frame: CGRect) {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue() else {
            fatalError("This device does not support Metal.")
        }
        commandQueue = queue
        ciContext = CIContext(mtlDevice: device, options: [.cacheIntermediates: false])
        super.init(frame: frame)

        backgroundColor = .black
        isUserInteractionEnabled = true

        metalView.device = device
        metalView.colorPixelFormat = .bgra8Unorm
        metalView.framebufferOnly = false
        metalView.isPaused = true
        metalView.enableSetNeedsDisplay = true
        metalView.autoResizeDrawable = true
        metalView.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        metalView.delegate = self
        metalView.isUserInteractionEnabled = false
        addSubview(metalView)

        metalView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            metalView.leadingAnchor.constraint(equalTo: leadingAnchor),
            metalView.trailingAnchor.constraint(equalTo: trailingAnchor),
            metalView.topAnchor.constraint(equalTo: topAnchor),
            metalView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Shows a new frame. Can be called from any thread.
    func display(_ image: CIImage) {
        lock.lock()
        latestImage = image
        lock.unlock()
        DispatchQueue.main.async { [weak self] in
            self?.metalView.setNeedsDisplay()
        }
    }

    // MARK: - MTKViewDelegate

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let drawable = view.currentDrawable,
              let commandBuffer = commandQueue.makeCommandBuffer() else { return }

        lock.lock()
        let image = latestImage
        lock.unlock()

        guard let image = image else {
            commandBuffer.present(drawable)
            commandBuffer.commit()
            return
        }

        let target = view.drawableSize
        let extent = image.extent
        guard target.width > 1, target.height > 1, extent.width > 1, extent.height > 1 else {
            commandBuffer.present(drawable)
            commandBuffer.commit()
            return
        }

        // Aspect fill: scale the image so it covers the target, then keep the
        // centered part of it.
        let scale = max(target.width / extent.width, target.height / extent.height)
        let scaled = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let fullW = extent.width * scale
        let fullH = extent.height * scale
        let crop = CGRect(
            x: scaled.extent.minX + (fullW - target.width) / 2,
            y: scaled.extent.minY + (fullH - target.height) / 2,
            width: target.width,
            height: target.height
        )
        // Keep the centre of the picture and move it to the origin, so the
        // whole texture is filled.
        let piece = scaled.cropped(to: crop)
        let fitted = piece.transformed(by: CGAffineTransform(translationX: -piece.extent.minX, y: -piece.extent.minY))
        ciContext.render(fitted, to: drawable.texture, commandBuffer: commandBuffer,
                         bounds: CGRect(origin: .zero, size: target), colorSpace: colorSpace)
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
}
