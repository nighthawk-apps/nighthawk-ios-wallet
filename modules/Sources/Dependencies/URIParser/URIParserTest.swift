//
//  URIParserTest.swift
//  stealth
//
//  Created by Lukáš Korba on 15.11.2022.
//

import ComposableArchitecture
import IssueReporting

extension URIParserClient: TestDependencyKey {
    public static let testValue = Self(
        parseAddressOrPaymentUri: unimplemented("\(Self.self).parseAddressOrPaymentUri", placeholder: .failed)
    )
}
