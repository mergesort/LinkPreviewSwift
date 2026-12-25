//
//  LinkPreviewTests.swift
//  LinkPreview
//
//  Created by Harlan Haskins on 1/19/25.
//

import Foundation
import LinkPreview
import SwiftSoup
import Testing

@Suite
struct LinkPreviewTests {
    @Test func simpleFile() async throws {
        let provider = LinkPreviewProvider()
        let preview = try await provider.load(from: URL(string: "https://apple.com")!)
        #expect(preview.description != nil)
        #expect(preview.title != nil)
    }

    @Test func descriptionFallback() async throws {
        let provider = LinkPreviewProvider()
        let preview = try await provider.load(html: """
        <head>
        <meta property="og:title" content="Title" />
        <meta name="description" content="Hello, world" />
        </head>
        """, url: URL(string: "https://example.com")!)
        #expect(preview.title == "Title")
        #expect(preview.description == "Hello, world")
    }

    @Test func titleFallback() async throws {
        let provider = LinkPreviewProvider()
        let preview = try await provider.load(html: """
        <head>
        <title>Title</title>
        <meta name="description" content="Hello, world" />
        </head>
        """, url: URL(string: "https://example.com")!)
        #expect(preview.title == "Title")
        #expect(preview.description == "Hello, world")
    }

    @Test(arguments: ["", " \t\n", "&nbsp;"])
    func blankOpenGraphTitleFallsBackToHTML(_ content: String) async throws {
        let provider = LinkPreviewProvider()
        provider.options.allowAdditionalRequests = false
        let preview = try await provider.load(html: """
        <title>HTML title</title>
        <meta property="og:title" content="\(content)" />
        """, url: URL(string: "https://example.com")!)
        #expect(preview.title == "HTML title")
    }

    @Test func blankTitleDoesNotReplaceAnOpenGraphTitle() async throws {
        let provider = LinkPreviewProvider()
        provider.options.allowAdditionalRequests = false
        let preview = try await provider.load(html: """
        <title>HTML title</title>
        <meta property="og:title" content="Open Graph title" />
        <meta name="og:title" content="" />
        """, url: URL(string: "https://example.com")!)
        #expect(preview.title == "Open Graph title")
    }

    @Test(arguments: ["", "<title>   </title>", "<title>&nbsp;</title>"])
    func blankTitleWithoutFallback(_ html: String) async throws {
        let provider = LinkPreviewProvider()
        provider.options.allowAdditionalRequests = false
        let preview = try await provider.load(html: """
        \(html)
        <meta property="og:title" content="" />
        """, url: URL(string: "https://example.com")!)
        #expect(preview.title == nil)
    }

    private func preview(html: String) async throws -> LinkPreview {
        let provider = LinkPreviewProvider()
        provider.options.allowAdditionalRequests = false
        return try await provider.load(html: html, url: URL(string: "https://example.com/article")!)
    }

    @Test func firstNonBlankHTMLDescriptionBeatsTwitter() async throws {
        let result = try await preview(html: """
        <meta name="twitter:description" content="Social" />
        <meta property="og:description" content="&nbsp;" />
        <meta name="description" content="" />
        <meta name="description" content="Article" />
        """)
        #expect(result.description == "Article")
    }

    @Test(arguments: ["twitter:image", "twitter:image:src"])
    func twitterCardFallbacks(_ property: String) async throws {
        let result = try await preview(html: """
        <meta name="twitter:description" content=" " />
        <meta name="twitter:description" content="Social" />
        <meta name="twitter:image:alt" content="Photo caption" />
        <meta name="\(property)" content="https://example.com/card.jpg" />
        """)
        #expect(result.description == "Social")
        #expect(result.imageURL?.absoluteString == "https://example.com/card.jpg")
    }

    @Test func blankDuplicatesPreserveOpenGraphValues() async throws {
        let result = try await preview(html: """
        <meta property="og:image" content="/cover.jpg" />
        <meta property="og:image" content=" " />
        <meta property="og:image:url" content="/other.jpg" />
        <meta property="og:description" content="Original" />
        <meta property="og:description" content="" />
        <meta name="description" content="HTML" />
        """)
        #expect(result.imageURL?.absoluteString == "https://example.com/cover.jpg")
        #expect(result.description == "Original")
    }

    @Test(arguments: ["og:image:url", "og:image:secure_url"])
    func alternateOpenGraphImageBeatsTwitter(_ property: String) async throws {
        let result = try await preview(html: """
        <meta name="twitter:image" content="/card.jpg" />
        <meta property="og:image" content="" />
        <meta property="\(property)" content="https://example.com/cover.jpg" />
        <meta property="og:image:width" content="640" />
        """)
        #expect(result.imageURL?.absoluteString == "https://example.com/cover.jpg")
        #expect(result.property(named: "image")?.metadata["width"] == "640")
    }

    @Test func resolvesValidImageFallbackRelativeToThePage() async throws {
        let provider = LinkPreviewProvider()
        provider.options.allowAdditionalRequests = false
        let result = try await provider.load(html: """
        <meta property="og:image" content="javascript:void(0)" />
        <meta property="og:image:url" content="other.jpg" />
        <meta property="og:image:secure_url" content="cover.jpg" />
        """, url: URL(string: "https://example.com/posts/article")!)
        #expect(result.imageURL?.absoluteString == "https://example.com/posts/cover.jpg")
    }

    @Test func ignoresEmptyMetadataAndImageCaptions() async throws {
        let result = try await preview(html: """
        <meta name="description" content=" " />
        <meta property="og:image" content="" />
        <meta name="twitter:image:alt" content="Caption" />
        """)
        #expect(result.description == nil)
        #expect(result.imageURL == nil)
    }

    @Test func skipsInvalidIconsAndMatchesRelTokens() async throws {
        let result = try await preview(html: """
        <link rel="icon" href="" />
        <link rel="icon" href=" " />
        <link rel="icon" href="#icon" />
        <link rel="icon" href="javascript:void(0)" />
        <link rel="mask-icon" href="/mask.svg" />
        <link rel="SHORTCUT   ICON" href="/valid.png" />
        """)
        #expect(result.faviconURL?.absoluteString == "https://example.com/valid.png")
    }

    @Test func dropbox() async throws {
        let provider = LinkPreviewProvider()
        let preview = try await provider.load(from: URL(string: "https://www.dropbox.com/scl/fi/9zhr8oqh8d49vgkvtn6jo/IMG_3996.HEIC?rlkey=iw62xieb2yrxtn0ujczl2lmkb&st=yq524xne&dl=0")!)
        #expect(preview.description != nil)
    }

    @Test func wikipedia() async throws {
        let provider = LinkPreviewProvider()
        let url = URL(string: "https://en.wikipedia.org/wiki/Italian_language")!
        let preview = try await provider.load(from: url)
        #expect(preview.description != nil)
    }

    @Test func wikipediaNoAdditionalRequests() async throws {
        let provider = LinkPreviewProvider()
        provider.options.allowAdditionalRequests = false
        let url = URL(string: "https://en.wikipedia.org/wiki/Italian_language")!
        let preview = try await provider.load(from: url)

        // We'll use the short description here
        #expect(preview.description == "Romance language")
    }

    @Test func spotify() async throws {
        let provider = LinkPreviewProvider()
        let preview = try await provider.load(from: URL(string: "https://open.spotify.com/track/5TFD2bmFKGhoCRbX61nXY5")!)
        #expect(preview.audioURL != nil)
    }

    @Test func semana() async throws {
        let provider = LinkPreviewProvider()
        let preview = try await provider.load(from: URL(string: "https://www.semana.com/quien-remplaza-presidente-vicepresidente/265823-3/")!)
        #expect(preview.description != nil)
    }

    @Test func relativeImageURL() async throws {
        let provider = LinkPreviewProvider()
        let preview = try await provider.load(from: URL(string: "https://app.graphite.dev")!)
        let imageURL = try #require(preview.imageURL)
        #expect(imageURL.absoluteString.hasPrefix("https://app.graphite.dev"))
    }

    @Test func customProcessor() async throws {
        enum CustomProcessor: MetadataProcessor {
            static var activationRule: MetadataProcessorActivationRule {
                .always
            }

            static func updateLinkPreview(
                _ preview: inout LinkPreview,
                for url: URL,
                document: Document?,
                options: MetadataProcessingOptions
            ) async {
                var title = preview.title ?? ""
                if let host = url.host {
                    if !title.isEmpty {
                        title += " • "
                    }
                    title += host
                }
                if !title.isEmpty {
                    preview.title = title
                }
            }
        }

        let provider = LinkPreviewProvider()
        provider.registerProcessor(CustomProcessor.self)
        let preview = try await provider.load(html: """
            <head>
            <title>Example Domain</title>
            </head>
            """, url: URL(string: "https://example.com")!
        )
        #expect(preview.title == "Example Domain • example.com")
    }
}
