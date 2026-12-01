import PDFKit
import SwiftUI
import UniformTypeIdentifiers
import VisionKit

/// Something the learner attached to a new lesson: text, or page images (photos, scans,
/// PDFs without a text layer). The model reads it once and turns it into lesson notes.
struct Material: Identifiable {
    enum Content { case text(String), images([Data]), pdf(Data, pages: Int) }

    let id = UUID()
    var name: String
    var content: Content

    var symbol: String {
        switch content {
        case .text: "doc.text"
        case .images(let pages): pages.count > 1 ? "doc.on.doc" : "photo"
        case .pdf: "doc.richtext"
        }
    }
    var detail: String {
        switch content {
        case .text(let s): "\(s.count.formatted()) characters"
        case .images(let pages): pages.count == 1 ? "1 page" : "\(pages.count) pages"
        case .pdf(_, let pages): pages == 1 ? "1 page PDF" : "\(pages) page PDF"
        }
    }

    static let fileTypes: [UTType] = [.plainText, .utf8PlainText, .text, .rtf, .pdf, .image, .commaSeparatedText, .html]
    private static let maxPages = 12
    private static let maxCharacters = 80_000

    /// Reads a file picked with the file importer.
    static func load(_ url: URL) throws -> Material {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let name = url.lastPathComponent
        let type = UTType(filenameExtension: url.pathExtension) ?? .data

        if type.conforms(to: .pdf) {
            // Kept as the file itself: it's read (Mistral OCR, or on-device) when the lesson starts.
            let data = try Data(contentsOf: url)
            guard let pdf = PDFDocument(data: data) else { throw LoadError(name: name) }
            return Material(name: name, content: .pdf(data, pages: pdf.pageCount))
        }
        if type.conforms(to: .image) {
            guard let image = UIImage(contentsOfFile: url.path), let data = jpeg(image) else { throw LoadError(name: name) }
            return Material(name: name, content: .images([data]))
        }
        if type.conforms(to: .rtf) || type.conforms(to: .html) {
            let options: [NSAttributedString.DocumentReadingOptionKey: Any] =
                [.documentType: type.conforms(to: .rtf) ? NSAttributedString.DocumentType.rtf : .html]
            let text = try NSAttributedString(url: url, options: options, documentAttributes: nil).string
            return Material(name: name, content: .text(clip(text)))
        }
        let data = try Data(contentsOf: url)
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw LoadError(name: name)
        }
        return Material(name: name, content: .text(clip(text)))
    }

    /// Reads a PDF without OCR: its text layer, or page images if it's a scan.
    static func readOnDevice(pdf data: Data) -> Content? {
        guard let pdf = PDFDocument(data: data) else { return nil }
        let text = (pdf.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if text.count >= 40 * pdf.pageCount { return .text(clip(text)) }
        let pages = (0..<min(pdf.pageCount, maxPages)).compactMap { i -> Data? in
            guard let page = pdf.page(at: i) else { return nil }
            return jpeg(page.thumbnail(of: CGSize(width: 1600, height: 1600), for: .mediaBox))
        }
        return .images(pages)
    }

    static func images(_ images: [UIImage], name: String) -> Material? {
        let pages = images.prefix(maxPages).compactMap(jpeg)
        return pages.isEmpty ? nil : Material(name: name, content: .images(pages))
    }

    /// Downscaled JPEG: plenty to read a textbook page, small enough to upload quickly.
    static func jpeg(_ image: UIImage) -> Data? {
        let longest = max(image.size.width, image.size.height)
        let scale = min(1, 1600 / max(longest, 1))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format)
            .image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
            .jpegData(compressionQuality: 0.75)
    }

    static func clip(_ text: String) -> String {
        text.count > maxCharacters ? String(text.prefix(maxCharacters)) + "\n[…cut off here]" : text
    }

    struct LoadError: LocalizedError {
        var name: String
        var errorDescription: String? { "Couldn't read \(name)." }
    }
}

/// The system document camera: finds the page edges, flattens and crops each page.
struct DocumentScanner: UIViewControllerRepresentable {
    let onFinish: ([UIImage]) -> Void

    static var isAvailable: Bool { VNDocumentCameraViewController.isSupported }

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let onFinish: ([UIImage]) -> Void
        init(onFinish: @escaping ([UIImage]) -> Void) { self.onFinish = onFinish }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFinishWith scan: VNDocumentCameraScan) {
            onFinish((0..<scan.pageCount).map { scan.imageOfPage(at: $0) })
        }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { onFinish([]) }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            onFinish([])
        }
    }
}
