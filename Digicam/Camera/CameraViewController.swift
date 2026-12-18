import UIKit
import AVFoundation
import CoreImage
import SuperwallKit

/// The main screen. It copies the iOS 12 Camera app layout:
///
///   top bar:   flash | HDR | timer
///   viewfinder: live, filtered preview (fills the screen)
///   bottom:    filter strip (when open) / filter button / mode carousel /
///              roll thumbnail / shutter / flip camera
final class CameraViewController: UIViewController, CameraControllerDelegate {
    private let camera = CameraController()
    private let previewView = PreviewView()
    private let store = PhotoStore.shared

    private let yellow = ModeCarouselView.highlightColor

    // Gradients that keep the white controls readable over the preview.
    private let topGradient = CAGradientLayer()
    private let bottomGradient = CAGradientLayer()

    // Top bar
    private let topBar = UIView()
    private let flashButton = UIButton(type: .custom)
    private let flashIcon = UIImageView()
    private let flashCaption = UILabel()
    private let hdrButton = UIButton(type: .custom)
    private let timerButton = UIButton(type: .custom)
    private let timerIcon = UIImageView()
    private let timerCaption = UILabel()

    // Bottom area
    private let bottomArea = UIView()
    private let controlsRow = UIView()
    private let shutterButton = ShutterButton()
    private let rollButton = UIButton(type: .custom)
    private let rollImageView = UIImageView()
    private let flipButton = UIButton(type: .custom)
    private let modeCarousel = ModeCarouselView()
    private let filterButtonRow = UIView()
    private let filterButton = UIButton(type: .custom)
    private let filterStrip = FilterStripView()
    private var filterStripHeight: NSLayoutConstraint!

    // Overlays
    private let blinkView = UIView()
    private let screenFlashView = UIView()
    private let focusBox = UIView()
    private let zoomLabel = UILabel()
    private let countdownLabel = UILabel()
    private let hudLabel = UILabel()
    private let recordingIndicator = UIView()
    private let recordingDot = UIView()
    private let recordingTimeLabel = UILabel()

    // Permission overlay
    private let permissionOverlay = UIView()
    private let permissionMessageLabel = UILabel()
    private let permissionSettingsButton = UIButton(type: .custom)

    // State
    private var selectedFilter: CameraFilter = .iphone5s
    private var flashMode: AVCaptureDevice.FlashMode = .auto
    private var torchOn = false
    private var hdrMode: HDRMode = .auto
    private var timerSeconds = 0
    private var currentMode: CameraMode = .photo
    private var isRecordingUI = false
    private var isFilterStripOpen = false
    private var isCapturing = false

    private var countdownTimer: Timer?
    private var recordingTimer: Timer?
    private var recordingStartDate: Date?
    private var currentZoom: CGFloat = 1
    private var pinchBaseZoom: CGFloat = 1
    private var zoomHideWorkItem: DispatchWorkItem?
    private var focusHideWorkItem: DispatchWorkItem?
    private var hudHideWorkItem: DispatchWorkItem?

    // MARK: - Lifecycle

    override var prefersStatusBarHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        camera.delegate = self
        camera.filter = selectedFilter

        buildPreviewAndGradients()
        buildOverlays()
        buildTopBar()
        buildBottomArea()
        buildPermissionOverlay()
        attachGestures()

        updateFlashAppearance()
        updateHDRAppearance()
        updateTimerAppearance()
        updateFilterButtonAppearance()
        refreshRollThumbnail()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        camera.start()
        refreshRollThumbnail()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        cancelCountdown()
        camera.stop()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let bounds = view.bounds
        let topHeight = view.safeAreaInsets.top + 72
        topGradient.frame = CGRect(x: 0, y: 0, width: bounds.width, height: topHeight)
        let bottomHeight = view.safeAreaInsets.bottom + 260
        bottomGradient.frame = CGRect(x: 0, y: bounds.height - bottomHeight, width: bounds.width, height: bottomHeight)
    }

    // MARK: - UI

    private func buildPreviewAndGradients() {
        previewView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(previewView)
        NSLayoutConstraint.activate([
            previewView.topAnchor.constraint(equalTo: view.topAnchor),
            previewView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            previewView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            previewView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])

        topGradient.colors = [UIColor(white: 0, alpha: 0.55).cgColor, UIColor(white: 0, alpha: 0).cgColor]
        topGradient.locations = [0, 1]
        view.layer.addSublayer(topGradient)

        bottomGradient.colors = [UIColor(white: 0, alpha: 0).cgColor, UIColor(white: 0, alpha: 0.68).cgColor]
        bottomGradient.locations = [0, 1]
        view.layer.addSublayer(bottomGradient)
    }

    private func buildOverlays() {
        // Viewfinder blink on capture.
        blinkView.backgroundColor = .black
        blinkView.alpha = 0
        blinkView.isUserInteractionEnabled = false
        blinkView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(blinkView)

        // White screen flash for the front camera.
        screenFlashView.backgroundColor = .white
        screenFlashView.alpha = 0
        screenFlashView.isUserInteractionEnabled = false
        screenFlashView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(screenFlashView)

        // Focus square.
        focusBox.bounds = CGRect(x: 0, y: 0, width: 74, height: 74)
        focusBox.layer.borderColor = yellow.cgColor
        focusBox.layer.borderWidth = 1.5
        focusBox.layer.cornerRadius = 2
        focusBox.backgroundColor = .clear
        focusBox.isHidden = true
        focusBox.isUserInteractionEnabled = false
        view.addSubview(focusBox)

        // Zoom pill.
        zoomLabel.textColor = .white
        zoomLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        zoomLabel.textAlignment = .center
        zoomLabel.backgroundColor = UIColor(white: 0, alpha: 0.55)
        zoomLabel.layer.cornerRadius = 12
        zoomLabel.clipsToBounds = true
        zoomLabel.alpha = 0
        zoomLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(zoomLabel)

        // Timer countdown.
        countdownLabel.font = .systemFont(ofSize: 130, weight: .thin)
        countdownLabel.textColor = .white
        countdownLabel.textAlignment = .center
        countdownLabel.isHidden = true
        countdownLabel.isUserInteractionEnabled = false
        countdownLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(countdownLabel)

        // Recording indicator.
        recordingIndicator.backgroundColor = UIColor(white: 0, alpha: 0.55)
        recordingIndicator.layer.cornerRadius = 14
        recordingIndicator.isHidden = true
        recordingIndicator.isUserInteractionEnabled = false
        recordingIndicator.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(recordingIndicator)

        recordingDot.backgroundColor = UIColor(red: 1.0, green: 0.23, blue: 0.19, alpha: 1.0)
        recordingDot.layer.cornerRadius = 5
        recordingDot.isUserInteractionEnabled = false
        recordingDot.translatesAutoresizingMaskIntoConstraints = false
        recordingIndicator.addSubview(recordingDot)

        recordingTimeLabel.textColor = .white
        recordingTimeLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
        recordingTimeLabel.text = "00:00"
        recordingTimeLabel.translatesAutoresizingMaskIntoConstraints = false
        recordingIndicator.addSubview(recordingTimeLabel)

        // HUD text.
        hudLabel.textColor = .white
        hudLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        hudLabel.textAlignment = .center
        hudLabel.numberOfLines = 0
        hudLabel.backgroundColor = UIColor(white: 0, alpha: 0.68)
        hudLabel.layer.cornerRadius = 16
        hudLabel.clipsToBounds = true
        hudLabel.alpha = 0
        hudLabel.isHidden = true
        hudLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hudLabel)

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            blinkView.topAnchor.constraint(equalTo: view.topAnchor),
            blinkView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            blinkView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            blinkView.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            screenFlashView.topAnchor.constraint(equalTo: view.topAnchor),
            screenFlashView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            screenFlashView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            screenFlashView.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            zoomLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            zoomLabel.topAnchor.constraint(equalTo: guide.topAnchor, constant: 62),
            zoomLabel.widthAnchor.constraint(equalToConstant: 54),
            zoomLabel.heightAnchor.constraint(equalToConstant: 24),

            countdownLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            countdownLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -20),

            recordingIndicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            recordingIndicator.topAnchor.constraint(equalTo: guide.topAnchor, constant: 62),
            recordingIndicator.heightAnchor.constraint(equalToConstant: 28),

            recordingDot.leadingAnchor.constraint(equalTo: recordingIndicator.leadingAnchor, constant: 10),
            recordingDot.centerYAnchor.constraint(equalTo: recordingIndicator.centerYAnchor),
            recordingDot.widthAnchor.constraint(equalToConstant: 10),
            recordingDot.heightAnchor.constraint(equalToConstant: 10),

            recordingTimeLabel.leadingAnchor.constraint(equalTo: recordingDot.trailingAnchor, constant: 6),
            recordingTimeLabel.trailingAnchor.constraint(equalTo: recordingIndicator.trailingAnchor, constant: -12),
            recordingTimeLabel.centerYAnchor.constraint(equalTo: recordingIndicator.centerYAnchor),

            hudLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            hudLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: 90),
            hudLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 28),
            hudLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -28),
            hudLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: 34)
        ])
    }

    private func buildTopBar() {
        topBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(topBar)

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            topBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topBar.topAnchor.constraint(equalTo: guide.topAnchor),
            topBar.heightAnchor.constraint(equalToConstant: 56)
        ])

        // Flash
        flashButton.translatesAutoresizingMaskIntoConstraints = false
        flashButton.addTarget(self, action: #selector(flashTapped), for: .touchUpInside)
        topBar.addSubview(flashButton)

        flashIcon.translatesAutoresizingMaskIntoConstraints = false
        flashIcon.contentMode = .scaleAspectFit
        flashIcon.tintColor = .white
        flashIcon.isUserInteractionEnabled = false
        flashButton.addSubview(flashIcon)

        flashCaption.translatesAutoresizingMaskIntoConstraints = false
        configureCaption(flashCaption)
        flashButton.addSubview(flashCaption)

        NSLayoutConstraint.activate([
            flashButton.leadingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: 12),
            flashButton.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            flashButton.widthAnchor.constraint(equalToConstant: 56),
            flashButton.heightAnchor.constraint(equalToConstant: 52),

            flashIcon.centerXAnchor.constraint(equalTo: flashButton.centerXAnchor),
            flashIcon.centerYAnchor.constraint(equalTo: flashButton.centerYAnchor, constant: -6),
            flashIcon.widthAnchor.constraint(equalToConstant: 30),
            flashIcon.heightAnchor.constraint(equalToConstant: 28),

            flashCaption.centerXAnchor.constraint(equalTo: flashButton.centerXAnchor),
            flashCaption.topAnchor.constraint(equalTo: flashIcon.bottomAnchor, constant: -1),
            flashCaption.widthAnchor.constraint(equalToConstant: 56)
        ])

        // HDR
        hdrButton.translatesAutoresizingMaskIntoConstraints = false
        hdrButton.addTarget(self, action: #selector(hdrTapped), for: .touchUpInside)
        topBar.addSubview(hdrButton)
        NSLayoutConstraint.activate([
            hdrButton.centerXAnchor.constraint(equalTo: topBar.centerXAnchor),
            hdrButton.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            hdrButton.widthAnchor.constraint(equalToConstant: 64),
            hdrButton.heightAnchor.constraint(equalToConstant: 44)
        ])

        // Timer
        timerButton.translatesAutoresizingMaskIntoConstraints = false
        timerButton.addTarget(self, action: #selector(timerTapped), for: .touchUpInside)
        topBar.addSubview(timerButton)

        timerIcon.translatesAutoresizingMaskIntoConstraints = false
        timerIcon.contentMode = .scaleAspectFit
        timerIcon.tintColor = .white
        timerIcon.isUserInteractionEnabled = false
        timerButton.addSubview(timerIcon)

        timerCaption.translatesAutoresizingMaskIntoConstraints = false
        configureCaption(timerCaption)
        timerButton.addSubview(timerCaption)

        NSLayoutConstraint.activate([
            timerButton.trailingAnchor.constraint(equalTo: topBar.trailingAnchor, constant: -12),
            timerButton.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            timerButton.widthAnchor.constraint(equalToConstant: 56),
            timerButton.heightAnchor.constraint(equalToConstant: 52),

            timerIcon.centerXAnchor.constraint(equalTo: timerButton.centerXAnchor),
            timerIcon.centerYAnchor.constraint(equalTo: timerButton.centerYAnchor, constant: -6),
            timerIcon.widthAnchor.constraint(equalToConstant: 28),
            timerIcon.heightAnchor.constraint(equalToConstant: 28),

            timerCaption.centerXAnchor.constraint(equalTo: timerButton.centerXAnchor),
            timerCaption.topAnchor.constraint(equalTo: timerIcon.bottomAnchor, constant: -1),
            timerCaption.widthAnchor.constraint(equalToConstant: 56)
        ])
    }

    private func configureCaption(_ label: UILabel) {
        label.font = .systemFont(ofSize: 8.5, weight: .semibold)
        label.textColor = .white
        label.textAlignment = .center
        label.isUserInteractionEnabled = false
    }

    private func buildBottomArea() {
        bottomArea.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bottomArea)

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            bottomArea.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bottomArea.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomArea.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -2)
        ])

        // Controls row: roll, shutter, flip camera.
        controlsRow.translatesAutoresizingMaskIntoConstraints = false
        bottomArea.addSubview(controlsRow)

        shutterButton.translatesAutoresizingMaskIntoConstraints = false
        shutterButton.style = .photo
        shutterButton.addTarget(self, action: #selector(shutterTapped), for: .touchUpInside)
        controlsRow.addSubview(shutterButton)

        rollButton.translatesAutoresizingMaskIntoConstraints = false
        rollButton.layer.cornerRadius = 5
        rollButton.clipsToBounds = true
        rollButton.addTarget(self, action: #selector(rollTapped), for: .touchUpInside)
        controlsRow.addSubview(rollButton)

        rollImageView.translatesAutoresizingMaskIntoConstraints = false
        rollImageView.contentMode = .scaleAspectFill
        rollImageView.clipsToBounds = true
        rollImageView.backgroundColor = UIColor(white: 0.2, alpha: 1)
        rollImageView.isUserInteractionEnabled = false
        rollButton.addSubview(rollImageView)

        flipButton.translatesAutoresizingMaskIntoConstraints = false
        flipButton.tintColor = .white
        flipButton.setImage(symbol("arrow.triangle.2.circlepath.camera", fallback: "arrow.triangle.2.circlepath", pointSize: 23), for: .normal)
        flipButton.addTarget(self, action: #selector(flipTapped), for: .touchUpInside)
        controlsRow.addSubview(flipButton)

        // Mode carousel.
        modeCarousel.translatesAutoresizingMaskIntoConstraints = false
        modeCarousel.onSelect = { [weak self] mode in
            self?.modeSelected(mode)
        }
        bottomArea.addSubview(modeCarousel)

        // Filter button row.
        filterButtonRow.translatesAutoresizingMaskIntoConstraints = false
        bottomArea.addSubview(filterButtonRow)

        filterButton.translatesAutoresizingMaskIntoConstraints = false
        filterButton.setImage(symbol("camera.filters", fallback: "camera", pointSize: 20), for: .normal)
        filterButton.tintColor = .white
        filterButton.addTarget(self, action: #selector(filterTapped), for: .touchUpInside)
        filterButtonRow.addSubview(filterButton)

        // Filter strip.
        filterStrip.translatesAutoresizingMaskIntoConstraints = false
        filterStrip.alpha = 0
        filterStrip.isHidden = true
        filterStrip.onSelect = { [weak self] filter in
            self?.selectFilter(filter)
        }
        bottomArea.addSubview(filterStrip)
        filterStripHeight = filterStrip.heightAnchor.constraint(equalToConstant: 0)

        NSLayoutConstraint.activate([
            controlsRow.leadingAnchor.constraint(equalTo: bottomArea.leadingAnchor),
            controlsRow.trailingAnchor.constraint(equalTo: bottomArea.trailingAnchor),
            controlsRow.bottomAnchor.constraint(equalTo: bottomArea.bottomAnchor),
            controlsRow.heightAnchor.constraint(equalToConstant: 84),

            shutterButton.centerXAnchor.constraint(equalTo: controlsRow.centerXAnchor),
            shutterButton.centerYAnchor.constraint(equalTo: controlsRow.centerYAnchor),
            shutterButton.widthAnchor.constraint(equalToConstant: 80),
            shutterButton.heightAnchor.constraint(equalToConstant: 80),

            rollButton.leadingAnchor.constraint(equalTo: controlsRow.leadingAnchor, constant: 24),
            rollButton.centerYAnchor.constraint(equalTo: controlsRow.centerYAnchor),
            rollButton.widthAnchor.constraint(equalToConstant: 50),
            rollButton.heightAnchor.constraint(equalToConstant: 50),

            rollImageView.topAnchor.constraint(equalTo: rollButton.topAnchor),
            rollImageView.bottomAnchor.constraint(equalTo: rollButton.bottomAnchor),
            rollImageView.leadingAnchor.constraint(equalTo: rollButton.leadingAnchor),
            rollImageView.trailingAnchor.constraint(equalTo: rollButton.trailingAnchor),

            flipButton.trailingAnchor.constraint(equalTo: controlsRow.trailingAnchor, constant: -18),
            flipButton.centerYAnchor.constraint(equalTo: controlsRow.centerYAnchor),
            flipButton.widthAnchor.constraint(equalToConstant: 54),
            flipButton.heightAnchor.constraint(equalToConstant: 54),

            modeCarousel.leadingAnchor.constraint(equalTo: bottomArea.leadingAnchor),
            modeCarousel.trailingAnchor.constraint(equalTo: bottomArea.trailingAnchor),
            modeCarousel.bottomAnchor.constraint(equalTo: controlsRow.topAnchor, constant: 0),
            modeCarousel.heightAnchor.constraint(equalToConstant: 38),

            filterButtonRow.leadingAnchor.constraint(equalTo: bottomArea.leadingAnchor),
            filterButtonRow.trailingAnchor.constraint(equalTo: bottomArea.trailingAnchor),
            filterButtonRow.bottomAnchor.constraint(equalTo: modeCarousel.topAnchor, constant: -2),
            filterButtonRow.heightAnchor.constraint(equalToConstant: 38),

            filterButton.trailingAnchor.constraint(equalTo: filterButtonRow.trailingAnchor, constant: -10),
            filterButton.centerYAnchor.constraint(equalTo: filterButtonRow.centerYAnchor),
            filterButton.widthAnchor.constraint(equalToConstant: 50),
            filterButton.heightAnchor.constraint(equalToConstant: 38),

            filterStrip.leadingAnchor.constraint(equalTo: bottomArea.leadingAnchor),
            filterStrip.trailingAnchor.constraint(equalTo: bottomArea.trailingAnchor),
            filterStrip.bottomAnchor.constraint(equalTo: filterButtonRow.topAnchor, constant: 0),
            filterStripHeight
        ])

        modeCarousel.select(.photo, animated: false)
    }

    private func buildPermissionOverlay() {
        permissionOverlay.translatesAutoresizingMaskIntoConstraints = false
        permissionOverlay.backgroundColor = UIColor(white: 0.04, alpha: 0.97)
        permissionOverlay.isHidden = true
        view.addSubview(permissionOverlay)

        let titleLabel = UILabel()
        titleLabel.text = "Camera not available"
        titleLabel.font = .systemFont(ofSize: 20, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.textAlignment = .center

        permissionMessageLabel.font = .systemFont(ofSize: 15)
        permissionMessageLabel.textColor = UIColor(white: 0.75, alpha: 1)
        permissionMessageLabel.textAlignment = .center
        permissionMessageLabel.numberOfLines = 0

        permissionSettingsButton.setTitle("Open Settings", for: .normal)
        permissionSettingsButton.setTitleColor(.black, for: .normal)
        permissionSettingsButton.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        permissionSettingsButton.backgroundColor = yellow
        permissionSettingsButton.layer.cornerRadius = 22
        permissionSettingsButton.addTarget(self, action: #selector(openSettings), for: .touchUpInside)

        let retryButton = UIButton(type: .custom)
        retryButton.setTitle("Try Again", for: .normal)
        retryButton.setTitleColor(.white, for: .normal)
        retryButton.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        retryButton.backgroundColor = .clear
        retryButton.layer.cornerRadius = 22
        retryButton.layer.borderWidth = 1
        retryButton.layer.borderColor = UIColor(white: 1, alpha: 0.6).cgColor
        retryButton.addTarget(self, action: #selector(retryTapped), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [titleLabel, permissionMessageLabel, permissionSettingsButton, retryButton])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        permissionOverlay.addSubview(stack)

        NSLayoutConstraint.activate([
            permissionOverlay.topAnchor.constraint(equalTo: view.topAnchor),
            permissionOverlay.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            permissionOverlay.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            permissionOverlay.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            stack.centerXAnchor.constraint(equalTo: permissionOverlay.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: permissionOverlay.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: permissionOverlay.leadingAnchor, constant: 28),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: permissionOverlay.trailingAnchor, constant: -28),

            permissionMessageLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 320),
            permissionSettingsButton.widthAnchor.constraint(equalToConstant: 190),
            permissionSettingsButton.heightAnchor.constraint(equalToConstant: 44),
            retryButton.widthAnchor.constraint(equalToConstant: 190),
            retryButton.heightAnchor.constraint(equalToConstant: 44)
        ])
    }

    private func attachGestures() {
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        previewView.addGestureRecognizer(tap)

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        previewView.addGestureRecognizer(pinch)

        let swipeUp = UISwipeGestureRecognizer(target: self, action: #selector(handleSwipeUp))
        swipeUp.direction = .up
        previewView.addGestureRecognizer(swipeUp)

        let swipeDown = UISwipeGestureRecognizer(target: self, action: #selector(handleSwipeDown))
        swipeDown.direction = .down
        previewView.addGestureRecognizer(swipeDown)

        let stripSwipeDown = UISwipeGestureRecognizer(target: self, action: #selector(handleSwipeDown))
        stripSwipeDown.direction = .down
        filterStrip.addGestureRecognizer(stripSwipeDown)
    }

    private func symbol(_ name: String, fallback: String, pointSize: CGFloat) -> UIImage? {
        let config = UIImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
        return UIImage(systemName: name, withConfiguration: config)
            ?? UIImage(systemName: fallback, withConfiguration: config)
    }

    // MARK: - Appearance

    private func updateFlashAppearance() {
        let config = UIImage.SymbolConfiguration(pointSize: 20, weight: .medium)
        if currentMode == .video {
            flashIcon.image = UIImage(systemName: torchOn ? "bolt.fill" : "bolt.slash.fill", withConfiguration: config)
                ?? UIImage(systemName: "bolt.fill", withConfiguration: config)
            flashIcon.tintColor = torchOn ? yellow : .white
            flashCaption.text = ""
            return
        }
        switch flashMode {
        case .auto:
            flashIcon.image = UIImage(systemName: "bolt.fill", withConfiguration: config)
            flashIcon.tintColor = .white
            flashCaption.text = "AUTO"
            flashCaption.textColor = .white
        case .on:
            flashIcon.image = UIImage(systemName: "bolt.fill", withConfiguration: config)
            flashIcon.tintColor = yellow
            flashCaption.text = "ON"
            flashCaption.textColor = yellow
        case .off:
            flashIcon.image = UIImage(systemName: "bolt.slash.fill", withConfiguration: config)
            flashIcon.tintColor = .white
            flashCaption.text = "OFF"
            flashCaption.textColor = .white
        @unknown default:
            break
        }
    }

    private func updateHDRAppearance() {
        var color: UIColor = .white
        var strike = false
        switch hdrMode {
        case .auto:
            break
        case .on:
            color = yellow
        case .off:
            strike = true
        }
        var attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 12, weight: .bold),
            .foregroundColor: color,
            .kern: 0.3
        ]
        if strike {
            attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            attributes[.strikethroughColor] = UIColor.white
        }
        hdrButton.setAttributedTitle(NSAttributedString(string: "HDR", attributes: attributes), for: .normal)
    }

    private func updateTimerAppearance() {
        let config = UIImage.SymbolConfiguration(pointSize: 20, weight: .medium)
        timerIcon.image = UIImage(systemName: "timer", withConfiguration: config) ?? UIImage(systemName: "clock", withConfiguration: config)
        if timerSeconds == 0 {
            timerIcon.tintColor = .white
            timerCaption.text = ""
        } else {
            timerIcon.tintColor = yellow
            timerCaption.text = "\(timerSeconds)s"
            timerCaption.textColor = yellow
        }
    }

    private func updateFilterButtonAppearance() {
        let active = isFilterStripOpen || selectedFilter != .original
        filterButton.tintColor = active ? yellow : .white
    }

    // MARK: - Actions

    @objc private func flashTapped() {
        UISelectionFeedbackGenerator().selectionChanged()
        if currentMode == .video {
            torchOn.toggle()
            camera.setTorch(torchOn)
            updateFlashAppearance()
            return
        }
        switch flashMode {
        case .auto: flashMode = .on
        case .on: flashMode = .off
        case .off: flashMode = .auto
        @unknown default: flashMode = .auto
        }
        camera.flashMode = flashMode
        updateFlashAppearance()
    }

    @objc private func hdrTapped() {
        UISelectionFeedbackGenerator().selectionChanged()
        switch hdrMode {
        case .auto: hdrMode = .on
        case .on: hdrMode = .off
        case .off: hdrMode = .auto
        }
        camera.hdrEnabled = (hdrMode == .on)
        updateHDRAppearance()
    }

    @objc private func timerTapped() {
        UISelectionFeedbackGenerator().selectionChanged()
        switch timerSeconds {
        case 0: timerSeconds = 3
        case 3: timerSeconds = 10
        default: timerSeconds = 0
        }
        updateTimerAppearance()
    }

    @objc private func flipTapped() {
        guard !isRecordingUI else {
            showHUD("Stop recording first")
            return
        }
        cancelCountdown()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()

        let transition = CATransition()
        transition.type = .flip
        transition.subtype = .fromRight
        transition.duration = 0.4
        transition.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        previewView.layer.add(transition, forKey: "cameraFlip")

        camera.switchCamera()
        currentZoom = 1
    }

    @objc private func filterTapped() {
        guard currentMode.usesFilters else { return }
        setFilterStrip(open: !isFilterStripOpen, animated: true)
    }

    @objc private func rollTapped() {
        let gallery = GalleryViewController()
        gallery.onClose = { [weak self] in
            self?.refreshRollThumbnail()
        }
        gallery.modalPresentationStyle = .fullScreen
        present(gallery, animated: true)
    }

    @objc private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    @objc private func retryTapped() {
        permissionOverlay.isHidden = true
        camera.start()
    }

    // MARK: - Shutter

    @objc private func shutterTapped() {
        if isRecordingUI {
            camera.stopRecording()
            return
        }
        if countdownTimer != nil {
            cancelCountdown()
            showHUD("Timer cancelled")
            return
        }
        guard currentMode.isSupported else { return }

        if currentMode == .video {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            runCountdown { [weak self] in
                self?.camera.startRecording()
            }
            return
        }

        guard !isCapturing else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        runCountdown { [weak self] in
            self?.takePhoto()
        }
    }

    private func takePhoto() {
        guard !isCapturing else { return }
        isCapturing = true
        camera.capturePhoto(square: currentMode == .square, hdr: hdrMode == .on)
        // Unlock the shutter if the capture never answers.
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            self?.isCapturing = false
        }
    }

    private func runCountdown(_ completion: @escaping () -> Void) {
        guard timerSeconds > 0 else {
            completion()
            return
        }
        cancelCountdown()
        var remaining = timerSeconds
        countdownLabel.text = "\(remaining)"
        countdownLabel.isHidden = false
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] t in
            guard let self = self else {
                t.invalidate()
                return
            }
            remaining -= 1
            if remaining <= 0 {
                t.invalidate()
                self.countdownTimer = nil
                self.countdownLabel.isHidden = true
                completion()
            } else {
                self.countdownLabel.text = "\(remaining)"
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        }
        countdownTimer = timer
    }

    private func cancelCountdown() {
        countdownTimer?.invalidate()
        countdownTimer = nil
        countdownLabel.isHidden = true
    }

    // MARK: - Modes and filters

    private func displayName(for mode: CameraMode) -> String {
        switch mode {
        case .sloMo: return "Slo-mo"
        case .video: return "Video"
        case .photo: return "Photo"
        case .square: return "Square"
        case .pano: return "Pano"
        case .timeLapse: return "Time-lapse"
        }
    }

    private func modeSelected(_ mode: CameraMode) {
        guard !isRecordingUI else {
            modeCarousel.reset(to: currentMode, animated: true)
            showHUD("Stop recording to change mode")
            return
        }
        guard mode.isSupported else {
            modeCarousel.reset(to: currentMode, animated: true)
            showHUD("\(displayName(for: mode)) is not included in this build")
            return
        }
        guard mode != currentMode else { return }

        cancelCountdown()
        setFilterStrip(open: false, animated: true)
        currentMode = mode
        camera.setMode(mode)

        shutterButton.style = (mode == .video) ? .video : .photo
        hdrButton.isHidden = !mode.usesFilters
        filterButtonRow.isHidden = !mode.usesFilters

        if mode == .video {
            torchOn = false
            camera.setTorch(false)
        }
        updateFlashAppearance()
    }

    private func setFilterStrip(open: Bool, animated: Bool) {
        guard open != isFilterStripOpen else { return }
        guard currentMode.usesFilters else { return }
        isFilterStripOpen = open
        if open {
            filterStrip.isHidden = false
            refreshFilterThumbnails()
        }
        filterStripHeight.constant = open ? 104 : 0
        updateFilterButtonAppearance()

        let changes = {
            self.filterStrip.alpha = open ? 1 : 0
            self.view.layoutIfNeeded()
        }
        if animated {
            UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseOut, .allowUserInteraction], animations: changes) { _ in
                if !open { self.filterStrip.isHidden = true }
            }
        } else {
            changes()
            filterStrip.isHidden = !open
        }
    }

    private func selectFilter(_ filter: CameraFilter) {
        selectedFilter = filter
        camera.filter = filter
        filterStrip.select(filter)
        updateFilterButtonAppearance()
    }

    private func refreshFilterThumbnails() {
        guard let snapshot = camera.previewSnapshot() else { return }
        let selected = selectedFilter
        let extent = snapshot.extent.integral
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var images: [CameraFilter: UIImage] = [:]
            for filter in CameraFilter.allCases {
                let output = FilterEngine.apply(filter, to: snapshot, hdr: false, includeGrain: true).cropped(to: extent)
                if let cg = FilterEngine.context.createCGImage(output, from: extent) {
                    images[filter] = UIImage(cgImage: cg)
                }
            }
            DispatchQueue.main.async {
                guard let self = self, self.isFilterStripOpen else { return }
                self.filterStrip.setThumbnails(images, selected: selected)
            }
        }
    }

    @objc private func handleSwipeUp() {
        if isRecordingUI { return }
        if currentMode.usesFilters {
            setFilterStrip(open: true, animated: true)
        }
    }

    @objc private func handleSwipeDown() {
        if isFilterStripOpen {
            setFilterStrip(open: false, animated: true)
        }
    }

    // MARK: - Gestures

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        let point = gesture.location(in: previewView)
        showFocusBox(at: point)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        camera.focus(atViewPoint: point, viewSize: previewView.bounds.size)
    }

    private func showFocusBox(at point: CGPoint) {
        focusHideWorkItem?.cancel()
        focusBox.isHidden = false
        focusBox.center = point
        focusBox.alpha = 1
        focusBox.transform = CGAffineTransform(scaleX: 1.25, y: 1.25)
        UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
            self.focusBox.transform = .identity
        }
        let work = DispatchWorkItem { [weak self] in
            UIView.animate(withDuration: 0.3, animations: {
                self?.focusBox.alpha = 0
            }, completion: { _ in
                self?.focusBox.isHidden = true
            })
        }
        focusHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3, execute: work)
    }

    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        if isRecordingUI { return }
        switch gesture.state {
        case .began:
            pinchBaseZoom = currentZoom
        case .changed:
            let factor = min(max(pinchBaseZoom * gesture.scale, 1), 5)
            currentZoom = factor
            camera.setZoom(factor)
            zoomHideWorkItem?.cancel()
            zoomLabel.text = String(format: "%.1f×", factor)
            zoomLabel.alpha = 1
        case .ended, .cancelled, .failed:
            zoomHideWorkItem?.cancel()
            let work = DispatchWorkItem { [weak self] in
                UIView.animate(withDuration: 0.25) {
                    self?.zoomLabel.alpha = 0
                }
            }
            zoomHideWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: work)
        default:
            break
        }
    }

    // MARK: - HUD and roll

    private func showHUD(_ text: String) {
        hudHideWorkItem?.cancel()
        hudLabel.text = text
        hudLabel.isHidden = false
        hudLabel.alpha = 0
        UIView.animate(withDuration: 0.18) {
            self.hudLabel.alpha = 1
        }
        let work = DispatchWorkItem { [weak self] in
            UIView.animate(withDuration: 0.3, animations: {
                self?.hudLabel.alpha = 0
            }, completion: { _ in
                self?.hudLabel.isHidden = true
            })
        }
        hudHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.9, execute: work)
    }

    private func refreshRollThumbnail() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let item = PhotoStore.shared.latestItem()
            let thumb = item.flatMap { PhotoStore.shared.thumbnail(for: $0, maxPixel: 220) }
            DispatchQueue.main.async {
                self?.rollImageView.image = thumb
            }
        }
    }

    private func setRollImage(_ image: UIImage?) {
        if let image = image {
            rollImageView.image = image
        }
    }

    // MARK: - Recording indicator

    private func startRecordingIndicator() {
        recordingStartDate = Date()
        recordingTimeLabel.text = "00:00"
        recordingIndicator.isHidden = false
        recordingDot.alpha = 1
        UIView.animate(withDuration: 0.6, delay: 0, options: [.repeat, .autoreverse, .curveEaseInOut, .allowUserInteraction]) {
            self.recordingDot.alpha = 0.3
        }
        recordingTimer?.invalidate()
        let timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self = self, let start = self.recordingStartDate else { return }
            let elapsed = Int(Date().timeIntervalSince(start))
            self.recordingTimeLabel.text = String(format: "%02d:%02d", elapsed / 60, elapsed % 60)
        }
        recordingTimer = timer
    }

    private func stopRecordingIndicator() {
        recordingTimer?.invalidate()
        recordingTimer = nil
        recordingStartDate = nil
        recordingIndicator.isHidden = true
        recordingDot.layer.removeAllAnimations()
        recordingDot.alpha = 1
    }

    // MARK: - CameraControllerDelegate

    func cameraController(_ controller: CameraController, didOutput frame: CIImage) {
        previewView.display(frame)
        if !permissionOverlay.isHidden {
            permissionOverlay.isHidden = true
        }
    }

    func cameraControllerWillCapturePhoto(_ controller: CameraController) {
        // The viewfinder blinks, like the old Camera app.
        blinkView.alpha = 0.85
        UIView.animate(withDuration: 0.22, delay: 0.08, options: [.curveEaseOut]) {
            self.blinkView.alpha = 0
        }
        // Front camera flash: the screen lights up white.
        if camera.position == .front, flashMode != .off, currentMode.usesFilters {
            screenFlashView.alpha = 1
            UIView.animate(withDuration: 0.5, delay: 0.05, options: [.curveEaseOut]) {
                self.screenFlashView.alpha = 0
            }
        }
    }

    func cameraController(_ controller: CameraController, didCapture image: UIImage) {
        isCapturing = false
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        store.savePhoto(image) { [weak self] item, message in
            guard let self = self else { return }
            if let item = item {
                self.setRollImage(self.store.thumbnail(for: item, maxPixel: 200))
                Task { @MainActor in
                    guard Superwall.isInitialized, Superwall.shared.eventTrackingBehavior == .all else { return }
                    let placement = "app_metric_photo_saved_completed"
                    guard case .placementNotFound = await Superwall.shared.getPresentationResult(forPlacement: placement) else { return }
                    Superwall.shared.register(placement: placement)
                }
            }
            if let message = message {
                self.showHUD(message)
            }
        }
    }

    func cameraController(_ controller: CameraController, didChangeRecording recording: Bool) {
        isRecordingUI = recording
        shutterButton.style = recording ? .recording : (currentMode == .video ? .video : .photo)
        if recording {
            startRecordingIndicator()
        } else {
            stopRecordingIndicator()
        }
    }

    func cameraController(_ controller: CameraController, didFinishVideoAt url: URL) {
        store.saveVideo(at: url) { [weak self] item, message in
            guard let self = self else { return }
            if let message = message {
                self.showHUD(message)
            } else {
                self.showHUD("Video saved")
            }
            if let item = item, let thumb = self.store.thumbnail(for: item, maxPixel: 200) {
                self.setRollImage(thumb)
            }
        }
    }

    func cameraController(_ controller: CameraController, didFailWith message: String, needsSettings: Bool) {
        isCapturing = false
        if needsSettings {
            permissionMessageLabel.text = message
            permissionSettingsButton.isHidden = false
            permissionOverlay.isHidden = false
        } else {
            showHUD(message)
        }
    }
}
