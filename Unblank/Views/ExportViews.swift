import PDFKit
import SwiftUI
import UIKit

/// A file ready to hand to the share sheet.
struct ShareFile: Identifiable {
    let id = UUID()
    let url: URL
}

/// The system share sheet, for Markdown and text files (EX-2).
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// Shows the PDF before sharing it (EX-1).
struct PDFPreviewView: View {
    let title: String
    let date: Date
    let markdown: String
    @Environment(\.dismiss) private var dismiss
    @State private var file: URL?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Group {
                if let file {
                    PDFKitView(url: file)
                        .ignoresSafeArea(edges: .bottom)
                } else if failed {
                    ContentUnavailableView("Couldn't make the PDF", systemImage: "exclamationmark.triangle")
                } else {
                    ProgressView("Making PDF…")
                }
            }
            .navigationTitle("PDF")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                if let file {
                    ToolbarItem(placement: .primaryAction) {
                        ShareLink(item: file) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
        .task {
            let data = Exporter.pdf(title: title, date: date, body: markdown)
            do {
                file = try Exporter.temporaryFile(named: Exporter.filename(for: title, extension: "pdf"), contents: data)
            } catch {
                failed = true
            }
        }
    }
}

private struct PDFKitView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.backgroundColor = .secondarySystemBackground
        view.document = PDFDocument(url: url)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {}
}
