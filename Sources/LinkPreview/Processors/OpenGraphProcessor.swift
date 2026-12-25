//
//  OpenGraphProcessor.swift
//  LinkPreview
//
//  Created by Harlan Haskins on 2/5/25.
//

import Foundation
import SwiftSoup

public enum OpenGraphProcessor: MetadataProcessor {
    public static var activationRule: MetadataProcessorActivationRule {
        .always
    }

    public static func updateLinkPreview(
        _ preview: inout LinkPreview,
        for url: URL,
        document: Document?,
        options: MetadataProcessingOptions
    ) async {
        guard let document else {
            return
        }
        var fallbackImages: [String: URL] = [:]
        let metaTags = try? document.select("meta")
        for metaTag in metaTags?.array() ?? [] {
            let propertyTag = try? metaTag.attr("property")
            let nameTag = try? metaTag.attr("name")
            guard let propertyNameTag = propertyTag?.nonEmpty ?? nameTag else {
                continue
            }
            var components = propertyNameTag.split(separator: ":")
            if components.count < 2 { continue }

            var isOpenGraph = false
            if components.first == "og" {
                isOpenGraph = true
                components.removeFirst()
            }

            let name = String(components.removeFirst())
            let content: String
            switch propertyNameTag {
            case "og:image", "og:image:url", "og:image:secure_url", "twitter:image", "twitter:image:src":
                guard let image = metaTag.webURL(for: "content") else { continue }
                if propertyNameTag != "og:image", isOpenGraph || fallbackImages[propertyNameTag] == nil {
                    fallbackImages[propertyNameTag] = image
                }
                content = image.absoluteString
            default:
                guard let value = try? metaTag.attr("content") else { continue }
                if ["og:title", "og:description", "twitter:description"].contains(propertyNameTag),
                   value.allSatisfy(\.isWhitespace) {
                    continue
                }
                content = value
            }
            var property = preview.properties[name, default: .init(name: name)]

            // Ignore redundant values, but treat OpenGraph data as authoritative.
            if components.isEmpty {
                if property.content == nil || isOpenGraph {
                    property.content = content
                }
            } else {
                let metadataName = name == "twitter" ? components.joined(separator: ":") : String(components[0])
                if property.metadata[metadataName] == nil || isOpenGraph {
                    property.metadata[metadataName] = content
                }
            }

            preview.properties[name] = property
        }

        if preview.imageURL == nil, !fallbackImages.isEmpty {
            preview.imageURL = fallbackImages["og:image:secure_url"] ?? fallbackImages["og:image:url"]
                ?? fallbackImages["twitter:image"] ?? fallbackImages["twitter:image:src"]
        }
    }
}

extension String {
    var nonEmpty: String? {
        isEmpty ? nil : self
    }
}
