import UIKit

private final class FilterCellView: UIControl {
    let thumbView = UIImageView()
    let titleLabel = UILabel()
    private let highlightBorder = UIView()
    var filter: CameraFilter = .original

    override init(frame: CGRect) {
        super.init(frame: frame)

        thumbView.translatesAutoresizingMaskIntoConstraints = false
        thumbView.contentMode = .scaleAspectFill
        thumbView.clipsToBounds = true
        thumbView.layer.cornerRadius = 4
        thumbView.backgroundColor = UIColor(white: 0.22, alpha: 1)
        thumbView.isUserInteractionEnabled = false
        addSubview(thumbView)

        highlightBorder.translatesAutoresizingMaskIntoConstraints = false
        highlightBorder.layer.cornerRadius = 5
        highlightBorder.layer.borderWidth = 2
        highlightBorder.layer.borderColor = ModeCarouselView.highlightColor.cgColor
        highlightBorder.isUserInteractionEnabled = false
        highlightBorder.isHidden = true
        addSubview(highlightBorder)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = UIFont.systemFont(ofSize: 10.5, weight: .semibold)
        titleLabel.textAlignment = .center
        titleLabel.textColor = .white
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.7
        titleLabel.isUserInteractionEnabled = false
        addSubview(titleLabel)

        NSLayoutConstraint.activate([
            thumbView.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            thumbView.centerXAnchor.constraint(equalTo: centerXAnchor),
            thumbView.widthAnchor.constraint(equalToConstant: 64),
            thumbView.heightAnchor.constraint(equalToConstant: 64),

            highlightBorder.topAnchor.constraint(equalTo: thumbView.topAnchor, constant: -3),
            highlightBorder.bottomAnchor.constraint(equalTo: thumbView.bottomAnchor, constant: 3),
            highlightBorder.leadingAnchor.constraint(equalTo: thumbView.leadingAnchor, constant: -3),
            highlightBorder.trailingAnchor.constraint(equalTo: thumbView.trailingAnchor, constant: 3),

            titleLabel.topAnchor.constraint(equalTo: thumbView.bottomAnchor, constant: 6),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setSelectedAppearance(_ selected: Bool) {
        highlightBorder.isHidden = !selected
        titleLabel.textColor = selected ? ModeCarouselView.highlightColor : .white
        thumbView.alpha = selected ? 1.0 : 0.82
    }
}

/// Horizontal strip of filter thumbnails with names, shown above the mode
/// carousel when the filter button is tapped. The thumbnails are live previews
/// of the current scene with each filter applied.
final class FilterStripView: UIView {
    var onSelect: ((CameraFilter) -> Void)?

    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private var cells: [CameraFilter: FilterCellView] = [:]

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = true

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.alwaysBounceHorizontal = true
        addSubview(scrollView)

        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .horizontal
        stack.alignment = .top
        stack.spacing = 8
        scrollView.addSubview(stack)

        for filter in CameraFilter.allCases {
            let cell = FilterCellView()
            cell.filter = filter
            cell.titleLabel.text = filter.title
            cell.addTarget(self, action: #selector(tapped(_:)), for: .touchUpInside)
            cells[filter] = cell
            stack.addArrangedSubview(cell)
            cell.widthAnchor.constraint(equalToConstant: 70).isActive = true
            cell.heightAnchor.constraint(equalToConstant: 94).isActive = true
        }

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            stack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 4),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -2),
            stack.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor, constant: -6)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setThumbnails(_ images: [CameraFilter: UIImage], selected: CameraFilter) {
        for (filter, cell) in cells {
            if let image = images[filter] {
                cell.thumbView.image = image
            }
            cell.setSelectedAppearance(filter == selected)
        }
    }

    func select(_ filter: CameraFilter) {
        for (item, cell) in cells {
            cell.setSelectedAppearance(item == filter)
        }
        if let cell = cells[filter], scrollView.bounds.width > 0 {
            let target = cell.convert(cell.bounds, to: scrollView)
            scrollView.scrollRectToVisible(target.insetBy(dx: -40, dy: 0), animated: true)
        }
    }

    @objc private func tapped(_ sender: FilterCellView) {
        UISelectionFeedbackGenerator().selectionChanged()
        select(sender.filter)
        onSelect?(sender.filter)
    }
}
