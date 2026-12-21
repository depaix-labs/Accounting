import Accounting
import Foundation
import HTML

extension StatementHTMLRenderer {
    @HTMLBuilder
    static func renderDocumentHeader(
        options: Options
    ) -> [any HTMLNode] {
        if let company = options.company {
            companyHeader(
                company,
                options: options
            )
        } else {
            basicHeader(options: options)
        }
    }

    @HTMLBuilder
    static func basicHeader(
        options: Options
    ) -> [any HTMLNode] {
        HTML.h1 {
            HTML.text(options.title)
        }

        if let subtitle = options.subtitle {
            HTML.div(["class": "subtitle"]) {
                HTML.text(subtitle)
            }
        }
    }

    static func companyHeader(
        _ company: Company,
        options: Options
    ) -> any HTMLNode {
        HTML.header(["class": "doc"]) {
            HTML.div(["class": "company"]) {
                let leftTitle = nonEmpty(company.name) ?? options.title

                HTML.h1 {
                    HTML.text(leftTitle)
                }

                if let kvk = company.kvk {
                    HTML.div(["class": "small"]) {
                        HTML.text(kvk)
                    }
                }

                if let address = company.address?.string,
                   !address.isEmpty {
                    for line in address.split(separator: "\n") {
                        HTML.div(["class": "small"]) {
                            HTML.text(String(line))
                        }
                    }
                }
            }

            HTML.div(["class": "meta"]) {
                HTML.div(["class": "title"]) {
                    HTML.text(options.title)
                }

                if let subtitle = options.subtitle {
                    HTML.div(["class": "subtitle"]) {
                        HTML.text(subtitle)
                    }
                }
            }
        }
    }
}
