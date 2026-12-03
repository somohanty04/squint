import UIKit

/// Built-in example images: a portrait lit from the upper left, and a beginner's pencil study of it
/// photographed at a slight angle on a desk. Both ship in the app bundle (the same files the web prototype embeds),
/// so the iPad and web examples give identical feedback.
enum Examples {
    static func reference() -> UIImage { load("example-reference") }
    static func drawingPhoto() -> UIImage { load("example-drawing") }

    private static func load(_ name: String) -> UIImage {
        if let url = Bundle.main.url(forResource: name, withExtension: "jpg"),
           let img = UIImage(contentsOfFile: url.path) {
            return img
        }
        // Should never happen in a correctly built app; a plain grey image keeps the app usable.
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 600, height: 450), format: fmt).image { r in
            UIColor.lightGray.setFill(); r.fill(CGRect(x: 0, y: 0, width: 600, height: 450))
        }
    }
}
