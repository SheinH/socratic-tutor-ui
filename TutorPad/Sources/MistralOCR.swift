import Foundation

/// Turns a PDF into Markdown with Mistral OCR. It reads scanned pages too and writes math as
/// LaTeX, so the notes model gets clean text instead of page images.
enum MistralOCR {
    private struct Request: Encodable {
        struct Document: Encodable {
            var type = "document_url"
            var document_url: String
        }
        var model = "mistral-ocr-latest"
        var document: Document
        var include_image_base64 = false
    }

    private struct Response: Decodable {
        struct Page: Decodable { var index: Int; var markdown: String }
        var pages: [Page]
    }

    static func markdown(pdf: Data, key: String) async throws -> String {
        var request = URLRequest(url: URL(string: "https://api.mistral.ai/v1/ocr")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 180
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(Request(document: .init(
            document_url: "data:application/pdf;base64," + pdf.base64EncodedString())))

        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw OpenRouter.Failure(message: "Mistral OCR failed: "
                + (String(data: data, encoding: .utf8)?.prefix(300).description ?? "no response"))
        }
        return try JSONDecoder().decode(Response.self, from: data).pages
            .sorted { $0.index < $1.index }
            .map(\.markdown)
            .joined(separator: "\n\n")
    }
}
