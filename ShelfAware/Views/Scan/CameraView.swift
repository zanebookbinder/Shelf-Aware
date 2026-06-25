import SwiftUI
import AVFoundation
import UIKit

// MARK: - UIViewControllerRepresentable

struct CameraView: UIViewControllerRepresentable {
    var onCapture: (UIImage) -> Void
    var onDismiss: () -> Void

    func makeUIViewController(context: Context) -> CameraViewController {
        let vc = CameraViewController()
        vc.onCapture = onCapture
        vc.onDismiss = onDismiss
        return vc
    }

    func updateUIViewController(_ uiViewController: CameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator() }
    class Coordinator {}
}

// MARK: - CameraViewController

final class CameraViewController: UIViewController {

    var onCapture: ((UIImage) -> Void)?
    var onDismiss: (() -> Void)?

    // AVCapture
    private var captureSession  = AVCaptureSession()
    private var videoOutput     = AVCapturePhotoOutput()
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var currentPosition: AVCaptureDevice.Position = .back
    private var isSessionRunning = false

    // Zoom
    private var currentDevice: AVCaptureDevice?
    private var lastZoomFactor: CGFloat = 1.0
    private let maxZoomCap: CGFloat = 5.0

    // UI
    private let shutterButton = UIButton(type: .custom)
    private let flipButton    = UIButton(type: .custom)
    private let closeButton   = UIButton(type: .custom)
    private let statusLabel   = UILabel()
    private let zoomLabel      = UILabel()

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        setupUI()
        checkPermissionAndSetup()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isSessionRunning {
            captureSession.stopRunning()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    // MARK: - Permission

    private func checkPermissionAndSetup() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            setupCamera(position: .back)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted {
                        self?.setupCamera(position: .back)
                    } else {
                        self?.showPermissionDenied()
                    }
                }
            }
        default:
            showPermissionDenied()
        }
    }

    private func showPermissionDenied() {
        statusLabel.text = "Camera access denied.\nPlease enable it in Settings."
        statusLabel.isHidden = false
        shutterButton.isEnabled = false
    }

    // MARK: - Camera Setup

    private func setupCamera(position: AVCaptureDevice.Position) {
        captureSession.stopRunning()
        captureSession = AVCaptureSession()
        captureSession.sessionPreset = .photo

        guard let device = bestCamera(for: position) else {
            statusLabel.text = "No camera found."
            statusLabel.isHidden = false
            return
        }

        do {
            let input = try AVCaptureDeviceInput(device: device)
            videoOutput = AVCapturePhotoOutput()
            guard captureSession.canAddInput(input), captureSession.canAddOutput(videoOutput) else { return }
            captureSession.addInput(input)
            captureSession.addOutput(videoOutput)
            currentDevice = device
            lastZoomFactor = 1.0   // a fresh device starts at 1×
        } catch {
            statusLabel.text = "Camera setup failed."
            statusLabel.isHidden = false
            return
        }

        let layer = AVCaptureVideoPreviewLayer(session: captureSession)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        previewLayer?.removeFromSuperlayer()
        view.layer.insertSublayer(layer, at: 0)
        previewLayer = layer

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.captureSession.startRunning()
            DispatchQueue.main.async {
                self?.isSessionRunning = true
            }
        }
    }

    private func bestCamera(for position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .builtInDualCamera],
            mediaType: .video,
            position: position
        )
        return discovery.devices.first
    }

    // MARK: - UI Setup

    private func setupUI() {
        // Pinch-to-zoom on the live preview.
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        view.addGestureRecognizer(pinch)

        // Zoom factor indicator (hidden until the user zooms).
        zoomLabel.textAlignment = .center
        zoomLabel.textColor = .white
        zoomLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        zoomLabel.backgroundColor = UIColor.black.withAlphaComponent(0.45)
        zoomLabel.layer.cornerRadius = 14
        zoomLabel.layer.masksToBounds = true
        zoomLabel.alpha = 0
        view.addSubview(zoomLabel)
        zoomLabel.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            zoomLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            zoomLabel.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -110),
            zoomLabel.widthAnchor.constraint(equalToConstant: 56),
            zoomLabel.heightAnchor.constraint(equalToConstant: 28)
        ])

        // Status label (hidden unless error)
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        statusLabel.textColor = .white
        statusLabel.font = .systemFont(ofSize: 16)
        statusLabel.isHidden = true
        view.addSubview(statusLabel)
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            statusLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            statusLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            statusLabel.widthAnchor.constraint(equalTo: view.widthAnchor, multiplier: 0.8)
        ])

        // Shutter button (added first so toolbar can anchor to it)
        shutterButton.backgroundColor = .white
        shutterButton.layer.cornerRadius = 35
        shutterButton.layer.borderWidth = 4
        shutterButton.layer.borderColor = UIColor.white.withAlphaComponent(0.5).cgColor
        shutterButton.addTarget(self, action: #selector(capturePhoto), for: .touchUpInside)
        view.addSubview(shutterButton)
        shutterButton.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            shutterButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            shutterButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20),
            shutterButton.widthAnchor.constraint(equalToConstant: 70),
            shutterButton.heightAnchor.constraint(equalToConstant: 70)
        ])

        // Bottom toolbar background — top pinned 20pt above the shutter button so it always covers it
        let toolbar = UIView()
        toolbar.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        view.insertSubview(toolbar, belowSubview: shutterButton)
        toolbar.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            toolbar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            toolbar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            toolbar.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            toolbar.topAnchor.constraint(equalTo: shutterButton.topAnchor, constant: -20)
        ])

        // Flip camera button
        let flipImage = UIImage(systemName: "camera.rotate.fill",
                                withConfiguration: UIImage.SymbolConfiguration(pointSize: 24))
        flipButton.setImage(flipImage, for: .normal)
        flipButton.tintColor = .white
        flipButton.addTarget(self, action: #selector(flipCamera), for: .touchUpInside)
        view.addSubview(flipButton)
        flipButton.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            flipButton.centerYAnchor.constraint(equalTo: shutterButton.centerYAnchor),
            flipButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -40)
        ])

        // Close button
        let closeImage = UIImage(systemName: "xmark.circle.fill",
                                 withConfiguration: UIImage.SymbolConfiguration(pointSize: 28))
        closeButton.setImage(closeImage, for: .normal)
        closeButton.tintColor = .white
        closeButton.addTarget(self, action: #selector(dismiss_), for: .touchUpInside)
        view.addSubview(closeButton)
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            closeButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            closeButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20)
        ])
    }

    // MARK: - Actions

    @objc private func capturePhoto() {
        let settings = AVCapturePhotoSettings()
        videoOutput.capturePhoto(with: settings, delegate: self)
    }

    @objc private func flipCamera() {
        currentPosition = currentPosition == .back ? .front : .back
        setupCamera(position: currentPosition)
    }

    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        guard let device = currentDevice else { return }
        let maxZoom = min(device.maxAvailableVideoZoomFactor, maxZoomCap)

        switch gesture.state {
        case .changed:
            let factor = max(1.0, min(lastZoomFactor * gesture.scale, maxZoom))
            apply(zoomFactor: factor, to: device)
            showZoomIndicator(factor)
        case .ended, .cancelled:
            lastZoomFactor = device.videoZoomFactor
            hideZoomIndicator()
        default:
            break
        }
    }

    private func apply(zoomFactor: CGFloat, to device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()
            device.videoZoomFactor = zoomFactor
            device.unlockForConfiguration()
        } catch {
            // Zoom is best-effort; ignore a transient lock failure.
        }
    }

    private func showZoomIndicator(_ factor: CGFloat) {
        zoomLabel.text = String(format: "%.1f×", factor)
        zoomLabel.alpha = 1
    }

    private func hideZoomIndicator() {
        UIView.animate(withDuration: 0.3, delay: 0.8, options: []) {
            self.zoomLabel.alpha = 0
        }
    }

    @objc private func dismiss_() {
        onDismiss?()
    }
}

// MARK: - AVCapturePhotoCaptureDelegate

extension CameraViewController: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingPhoto photo: AVCapturePhoto,
                     error: Error?) {
        guard error == nil,
              let data  = photo.fileDataRepresentation(),
              let image = UIImage(data: data) else { return }
        onCapture?(image)
    }
}
