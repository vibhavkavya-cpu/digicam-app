import UIKit
import AVFoundation
import AVKit

// MARK: - Gallery

/// The photo roll: a grid of every photo and video the app captured.
final class GalleryViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    var onClose: (() -> Void)?

    private let store = PhotoStore.shared
    private var items: [PhotoStore.Item] = []
    private var collectionView: UICollectionView!
    private let emptyLabel = UILabel()

    private let highlightColor = ModeCarouselView.highlightColor

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        let titleLabel = UILabel()
        titleLabel.text = "Photos"
        titleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        let doneButton = UIButton(type: .system)
        doneButton.setTitle("Done", for: .normal)
        doneButton.titleLabel?.font = .systemFont(ofSize: 17)
        doneButton.tintColor = highlightColor
        doneButton.addTarget(self, action: #selector(close), for: .touchUpInside)
        doneButton.translatesAutoresizingMaskIntoConstraints = false

        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 2
        layout.minimumLineSpacing = 2
        layout.sectionInset = UIEdgeInsets(top: 2, left: 2, bottom: 2, right: 2)

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .black
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(GalleryCell.self, forCellWithReuseIdentifier: "GalleryCell")
        collectionView.translatesAutoresizingMaskIntoConstraints = false

        emptyLabel.text = "No photos yet.\nPhotos and videos you take appear here."
        emptyLabel.numberOfLines = 0
        emptyLabel.textAlignment = .center
        emptyLabel.textColor = UIColor(white: 0.6, alpha: 1)
        emptyLabel.font = .systemFont(ofSize: 15)
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(collectionView)
        view.addSubview(titleLabel)
        view.addSubview(doneButton)
        view.addSubview(emptyLabel)

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            doneButton.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 12),
            doneButton.topAnchor.constraint(equalTo: guide.topAnchor, constant: 6),
            doneButton.heightAnchor.constraint(equalToConstant: 44),
            doneButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 60),

            titleLabel.centerXAnchor.constraint(equalTo: guide.centerXAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: doneButton.centerYAnchor),

            collectionView.topAnchor.constraint(equalTo: doneButton.bottomAnchor, constant: 6),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: guide.leadingAnchor, constant: 24),
            emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: guide.trailingAnchor, constant: -24)
        ])

        reload()
    }

    private func reload() {
        items = store.items()
        emptyLabel.isHidden = !items.isEmpty
        collectionView.reloadData()
    }

    @objc private func close() {
        onClose?()
        dismiss(animated: true)
    }

    // MARK: - UICollectionViewDataSource

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        items.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "GalleryCell", for: indexPath) as! GalleryCell
        cell.configure(item: items[indexPath.item], store: store)
        return cell
    }

    // MARK: - UICollectionViewDelegateFlowLayout

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let side = floor((collectionView.bounds.width - 8) / 3)
        return CGSize(width: side, height: side)
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let detail = PhotoDetailViewController(item: items[indexPath.item])
        detail.onDelete = { [weak self] in
            self?.reload()
        }
        detail.modalPresentationStyle = .fullScreen
        present(detail, animated: true)
    }
}

// MARK: - Cell

private final class GalleryCell: UICollectionViewCell {
    private let imageView = UIImageView()
    private let videoBadge = UIImageView()
    private var currentURL: URL?

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = UIColor(white: 0.12, alpha: 1)

        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(imageView)

        videoBadge.image = UIImage(systemName: "video.fill")
        videoBadge.tintColor = .white
        videoBadge.contentMode = .scaleAspectFit
        videoBadge.translatesAutoresizingMaskIntoConstraints = false
        videoBadge.isHidden = true
        contentView.addSubview(videoBadge)

        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: contentView.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            imageView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),

            videoBadge.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -6),
            videoBadge.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
            videoBadge.widthAnchor.constraint(equalToConstant: 18),
            videoBadge.heightAnchor.constraint(equalToConstant: 18)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageView.image = nil
        currentURL = nil
    }

    func configure(item: PhotoStore.Item, store: PhotoStore) {
        let url = item.url
        currentURL = url
        imageView.image = nil
        videoBadge.isHidden = !item.isVideo

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let thumb = store.thumbnail(for: item, maxPixel: 420)
            DispatchQueue.main.async {
                guard let self = self, self.currentURL == url else { return }
                self.imageView.image = thumb
            }
        }
    }
}

// MARK: - Detail

/// Full-screen view of one photo or video, with Share and Delete.
final class PhotoDetailViewController: UIViewController {
    private let item: PhotoStore.Item
    private let store = PhotoStore.shared
    var onDelete: (() -> Void)?

    private let imageView = UIImageView()
    private let contentContainer = UIView()
    private let titleLabel = UILabel()
    private var player: AVPlayer?
    private var playerController: AVPlayerViewController?

    init(item: PhotoStore.Item) {
        self.item = item
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        let backButton = UIButton(type: .system)
        let backImage = UIImage(systemName: "chevron.left", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold))
        backButton.setImage(backImage, for: .normal)
        backButton.setTitle(" Photos", for: .normal)
        backButton.titleLabel?.font = .systemFont(ofSize: 17)
        backButton.tintColor = ModeCarouselView.highlightColor
        backButton.addTarget(self, action: #selector(close), for: .touchUpInside)
        backButton.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.text = Self.dateFormatter.string(from: item.date)
        titleLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        contentContainer.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.backgroundColor = .black
        view.addSubview(contentContainer)

        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = .black
        imageView.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(imageView)

        let shareButton = makeBarButton(title: "Share", background: UIColor(white: 0.2, alpha: 1), textColor: .white)
        shareButton.addTarget(self, action: #selector(share), for: .touchUpInside)

        let deleteButton = makeBarButton(title: "Delete", background: UIColor(red: 0.85, green: 0.2, blue: 0.18, alpha: 1), textColor: .white)
        deleteButton.addTarget(self, action: #selector(deleteItem), for: .touchUpInside)

        view.addSubview(backButton)
        view.addSubview(titleLabel)
        view.addSubview(shareButton)
        view.addSubview(deleteButton)

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            backButton.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 8),
            backButton.topAnchor.constraint(equalTo: guide.topAnchor, constant: 6),
            backButton.heightAnchor.constraint(equalToConstant: 44),

            titleLabel.centerXAnchor.constraint(equalTo: guide.centerXAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: backButton.centerYAnchor),

            contentContainer.topAnchor.constraint(equalTo: backButton.bottomAnchor, constant: 4),
            contentContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            contentContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            contentContainer.bottomAnchor.constraint(equalTo: shareButton.topAnchor, constant: -12),

            imageView.topAnchor.constraint(equalTo: contentContainer.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor),
            imageView.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),

            deleteButton.centerYAnchor.constraint(equalTo: shareButton.centerYAnchor),
            deleteButton.heightAnchor.constraint(equalToConstant: 46),
            deleteButton.widthAnchor.constraint(equalToConstant: 150),
            deleteButton.trailingAnchor.constraint(equalTo: guide.centerXAnchor, constant: -8),
            deleteButton.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -12),

            shareButton.centerYAnchor.constraint(equalTo: deleteButton.centerYAnchor),
            shareButton.heightAnchor.constraint(equalToConstant: 46),
            shareButton.widthAnchor.constraint(equalToConstant: 150),
            shareButton.leadingAnchor.constraint(equalTo: guide.centerXAnchor, constant: 8)
        ])

        loadContent()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        player?.pause()
    }

    private func loadContent() {
        if item.isVideo {
            let player = AVPlayer(url: item.url)
            self.player = player
            let controller = AVPlayerViewController()
            controller.player = player
            controller.videoGravity = .resizeAspect
            controller.view.backgroundColor = .black
            addChild(controller)
            controller.view.translatesAutoresizingMaskIntoConstraints = false
            contentContainer.addSubview(controller.view)
            NSLayoutConstraint.activate([
                controller.view.topAnchor.constraint(equalTo: contentContainer.topAnchor),
                controller.view.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor),
                controller.view.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
                controller.view.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor)
            ])
            controller.didMove(toParent: self)
            playerController = controller
        } else {
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let self = self else { return }
                let image = UIImage(contentsOfFile: self.item.url.path)
                DispatchQueue.main.async {
                    self.imageView.image = image
                }
            }
        }
    }

    private func makeBarButton(title: String, background: UIColor, textColor: UIColor) -> UIButton {
        let button = UIButton(type: .custom)
        button.setTitle(title, for: .normal)
        button.setTitleColor(textColor, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
        button.backgroundColor = background
        button.layer.cornerRadius = 23
        button.translatesAutoresizingMaskIntoConstraints = false
        return button
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    @objc private func close() {
        dismiss(animated: true)
    }

    @objc private func share() {
        player?.pause()
        let controller = UIActivityViewController(activityItems: [item.url], applicationActivities: nil)
        controller.popoverPresentationController?.sourceView = view
        controller.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        present(controller, animated: true)
    }

    @objc private func deleteItem() {
        let alert = UIAlertController(title: "Delete this \(item.isVideo ? "video" : "photo")?",
                                      message: "It will be removed from the app. Copies already saved to Photos stay there.",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak self] _ in
            guard let self = self else { return }
            self.player?.pause()
            self.store.delete(self.item) { [weak self] in
                self?.onDelete?()
                self?.dismiss(animated: true)
            }
        })
        present(alert, animated: true)
    }
}
