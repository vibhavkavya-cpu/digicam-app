import UIKit

/// The iOS 12 style shutter button: a thin white ring and a filled core.
/// Photo mode: white core. Video mode: red core. Recording: red rounded square.
final class ShutterButton: UIControl {
    enum Style {
        case photo
        case video
        case recording
    }

    private let ring = UIView()
    private let core = UIView()
    private var coreWidth: NSLayoutConstraint!
    private var coreHeight: NSLayoutConstraint!

    private static let cameraYellow = UIColor(red: 1.0, green: 0.80, blue: 0.0, alpha: 1.0)
    private static let recordRed = UIColor(red: 1.0, green: 0.23, blue: 0.19, alpha: 1.0)

    var style: Style = .photo {
        didSet {
            if oldValue != style { applyStyle(animated: true) }
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear

        ring.translatesAutoresizingMaskIntoConstraints = false
        ring.isUserInteractionEnabled = false
        ring.layer.borderColor = UIColor.white.cgColor
        ring.layer.borderWidth = 3
        ring.layer.cornerRadius = 36
        addSubview(ring)

        core.translatesAutoresizingMaskIntoConstraints = false
        core.isUserInteractionEnabled = false
        core.backgroundColor = .white
        core.layer.cornerRadius = 31
        addSubview(core)

        coreWidth = core.widthAnchor.constraint(equalToConstant: 62)
        coreHeight = core.heightAnchor.constraint(equalToConstant: 62)

        NSLayoutConstraint.activate([
            ring.centerXAnchor.constraint(equalTo: centerXAnchor),
            ring.centerYAnchor.constraint(equalTo: centerYAnchor),
            ring.widthAnchor.constraint(equalToConstant: 72),
            ring.heightAnchor.constraint(equalToConstant: 72),
            core.centerXAnchor.constraint(equalTo: centerXAnchor),
            core.centerYAnchor.constraint(equalTo: centerYAnchor),
            coreWidth,
            coreHeight
        ])

        addTarget(self, action: #selector(handleDown), for: .touchDown)
        addTarget(self, action: #selector(handleUp), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        applyStyle(animated: false)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func applyStyle(animated: Bool) {
        let big: CGFloat = 62
        let small: CGFloat = 30
        let changes = {
            switch self.style {
            case .photo:
                self.core.backgroundColor = .white
                self.core.layer.cornerRadius = big / 2
                self.coreWidth.constant = big
                self.coreHeight.constant = big
            case .video:
                self.core.backgroundColor = ShutterButton.recordRed
                self.core.layer.cornerRadius = big / 2
                self.coreWidth.constant = big
                self.coreHeight.constant = big
            case .recording:
                self.core.backgroundColor = ShutterButton.recordRed
                self.core.layer.cornerRadius = 6
                self.coreWidth.constant = small
                self.coreHeight.constant = small
            }
            self.layoutIfNeeded()
        }
        if animated {
            UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseInOut, .allowUserInteraction]) {
                changes()
            }
        } else {
            changes()
        }
    }

    @objc private func handleDown() {
        UIView.animate(withDuration: 0.12, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
            self.core.transform = CGAffineTransform(scaleX: 0.86, y: 0.86)
        }
    }

    @objc private func handleUp() {
        UIView.animate(withDuration: 0.16, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
            self.core.transform = .identity
        }
    }
}
