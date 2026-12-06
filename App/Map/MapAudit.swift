// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

#if DEBUG
    import MapKit
    import UIKit
    import CardinalCore

    /// Checks that the map's dots land where they should. Launch with `-mapAudit YES`: Cardinal
    /// draws every airport and museum, zoomed in over satellite imagery with its dot on top, into one
    /// contact sheet at `tmp/map-audit.png` in the app's container. Debug builds only.
    @MainActor
    enum MapAudit {
        struct Place {
            let label: String
            let lat: Double
            let lon: Double
        }

        /// `-mapAuditOnly KDCA,KHWY` limits the sheet to those, and `-mapAuditMeters 600` zooms in.
        static func run(_ catalog: Catalog) {
            let only = UserDefaults.standard.string(forKey: "mapAuditOnly").map {
                Set($0.split(separator: ",").map(String.init))
            }
            let meters = UserDefaults.standard.double(forKey: "mapAuditMeters")
            span = meters > 0 ? meters : 2200
            let all =
                catalog.airports.map { a in
                    Place(label: a.id, lat: a.pinCoordinate.latitude, lon: a.pinCoordinate.longitude)
                }
                + catalog.museums.map { Place(label: $0.code, lat: $0.lat, lon: $0.lon) }
            let places = only.map { o in all.filter { o.contains($0.label) } } ?? all
            Task { @MainActor in
                var tiles: [(Place, UIImage)] = []
                for p in places { if let image = await tile(p) { tiles.append((p, image)) } }
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("map-audit.png")
                try? sheet(tiles).pngData()?.write(to: url)
                print("MapAudit wrote \(tiles.count) of \(places.count) to \(url.path)")
            }
        }

        static let side: CGFloat = 220
        private static var span: Double = 2200

        private static func tile(_ p: Place) async -> UIImage? {
            let o = MKMapSnapshotter.Options()
            let c = CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon)
            o.region = MKCoordinateRegion(center: c, latitudinalMeters: span, longitudinalMeters: span)
            o.size = CGSize(width: side, height: side)
            o.scale = 2
            o.preferredConfiguration = MKHybridMapConfiguration()
            guard let shot = try? await MKMapSnapshotter(options: o).start() else { return nil }
            return UIGraphicsImageRenderer(size: o.size).image { _ in
                shot.image.draw(at: .zero)
                let pt = shot.point(for: c)
                let ring = UIBezierPath(ovalIn: CGRect(x: pt.x - 7, y: pt.y - 7, width: 14, height: 14))
                UIColor.systemRed.setStroke()
                ring.lineWidth = 3
                ring.stroke()
            }
        }

        private static func sheet(_ tiles: [(Place, UIImage)]) -> UIImage {
            let cols = 8
            let label: CGFloat = 22
            let rows = (tiles.count + cols - 1) / cols
            let size = CGSize(width: CGFloat(cols) * side, height: CGFloat(rows) * (side + label))
            return UIGraphicsImageRenderer(size: size).image { ctx in
                UIColor.black.setFill()
                ctx.fill(CGRect(origin: .zero, size: size))
                for (i, (p, image)) in tiles.enumerated() {
                    let origin = CGPoint(x: CGFloat(i % cols) * side, y: CGFloat(i / cols) * (side + label))
                    image.draw(at: CGPoint(x: origin.x, y: origin.y + label))
                    (p.label as NSString).draw(
                        at: CGPoint(x: origin.x + 6, y: origin.y + 2),
                        withAttributes: [
                            .font: UIFont.monospacedSystemFont(ofSize: 15, weight: .bold),
                            .foregroundColor: UIColor.white,
                        ])
                }
            }
        }
    }
#endif
