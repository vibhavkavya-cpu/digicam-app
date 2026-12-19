import UIKit

private final class ModeButton: UIButton {
    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: size.width + 44, height: size.height + 14)
    }
}

/// The iOS 12 mode carousel: SLO-MO | VIDEO | PHOTO | SQUARE | PANO | TIMELAPSE.
/// The selected mode is yellow, the others are white. Swipe to move between
/// modes, or tap a mode.
final class ModeCarouselView: UIView, UIScrollViewDelegate {
    static let highlightColor = UIColor(red: 1.0, green: 0.80, blue: 0.0, alpha: 1.0)

    var onSelect: ((CameraMode) -> Void)?
    private(set) var selectedMode: CameraMode = .photo

    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private var buttons: [CameraMode: ModeButton] = [:]; private var didCenterFirst = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.alwaysBounceHorizontal = true
        scrollView.alwaysBounceVertical = false
        scrollView.delegate = self
        scrollView.decelerationRate = .fast
        addSubview(scrollView)

        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .horizontal
        stack.alignment = .center
        stack.distribution = .fill
        stack.spacing = 0
        scrollView.addSubview(stack)

        for mode in CameraMode.allCases {
            let button = ModeButton(type: .custom)
            button.setTitle(mode.title, for: .normal)
            button.titleLabel?.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
            button.titleLabel?.adjustsFontSizeToFitWidth = false
            button.setTitleColor(.white, for: .normal)
            button.setTitleColor(ModeCarouselView.highlightColor, for: .selected)
            button.tag = mode.rawValue
            button.addTarget(self, action: #selector(tapped(_:)), for: .touchUpInside)
            buttons[mode] = button
            stack.addArrangedSubview(button)
        }

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            stack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            stack.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor)
        ])

        updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let inset = bounds.width / 2
        scrollView.contentInset = UIEdgeInsets(top: 0, left: inset, bottom: 0, right: inset)
        if !didCenterFirst, bounds.width > 0 {
            didCenterFirst = true
            let mode = selectedMode
            DispatchQueue.main.async { [weak self] in
                self?.center(mode, animated: false)
            }
        }
    }

    func select(_ mode: CameraMode, animated: Bool, notify: Bool = false) {
        selectedMode = mode
        updateColors()
        if notify { onSelect?(mode) }
        center(mode, animated: animated)
    }

    /// Moves the carousel without calling the callback (used to undo a choice).
    func reset(to mode: CameraMode, animated: Bool) {
        select(mode, animated: animated, notify: false)
    }

    private func updateColors() {
        for (mode, button) in buttons {
            let selected = (mode == selectedMode)
            button.isSelected = selected
            button.setTitleColor(selected ? ModeCarouselView.highlightColor : .white, for: .normal)
            button.setTitleColor(selected ? ModeCarouselView.highlightColor : .white, for: .selected)
        }
    }

    private func center(_ mode: CameraMode, animated: Bool) {
        guard let button = buttons[mode], scrollView.bounds.width > 0 else { return }
        layoutIfNeeded()
        let x = button.center.x - scrollView.bounds.width / 2
        let minX = -scrollView.contentInset.left
        let maxX = max(minX, scrollView.contentSize.width - scrollView.bounds.width + scrollView.contentInset.right)
        let clamped = min(max(x, minX), maxX)
        scrollView.setContentOffset(CGPoint(x: clamped, y: 0), animated: animated)
    }

    @objc private func tapped(_ sender: UIButton) {
        guard let mode = CameraMode(rawValue: sender.tag) else { return }
        if mode == selectedMode { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        select(mode, animated: true, notify: true)
    }

    // MARK: - UIScrollViewDelegate

    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        let centerX = targetContentOffset.pointee.x + scrollView.bounds.width / 2
        var best: CameraMode?
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for (mode, button) in buttons {
            let distance = abs(button.center.x - centerX)
            if distance < bestDistance {
                bestDistance = distance
                best = mode
            }
        }
        guard let nearest = best else { return }
        // Snap so the nearest mode lands in the center.
        let snapped = buttons[nearest]?.center.x ?? centerX
        targetContentOffset.pointee.x = snapped - scrollView.bounds.width / 2
        if nearest != selectedMode {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            selectedMode = nearest
            updateColors()
            // Tell the owner after the scroll settles. The owner may reject the
            // mode and ask the carousel to reset.
            DispatchQueue.main.async { [weak self] in
                self?.onSelect?(nearest)
            }
        }
    }
}
