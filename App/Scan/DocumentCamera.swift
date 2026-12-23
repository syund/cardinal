// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import SwiftUI
import VisionKit

/// VisionKit's document camera: it finds the page's edges and flattens each photo.
struct DocumentCamera: UIViewControllerRepresentable {
    /// The pages scanned, none if the pilot closed the camera.
    let done: (Result<[PassportScanModel.Photo], any Error>) -> Void

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    @MainActor
    final class Coordinator: NSObject, @MainActor VNDocumentCameraViewControllerDelegate {
        let done: (Result<[PassportScanModel.Photo], any Error>) -> Void
        init(done: @escaping (Result<[PassportScanModel.Photo], any Error>) -> Void) { self.done = done }

        func documentCameraViewController(
            _ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan
        ) {
            done(
                .success(
                    (0..<scan.pageCount).map { page in
                        { @MainActor in try await PassportPhoto.upright(scan.imageOfPage(at: page)) }
                    }))
        }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            done(.success([]))
        }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            done(.failure(error))
        }
    }
}
