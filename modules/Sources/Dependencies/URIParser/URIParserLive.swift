//
//  URIParserLive.swift
//  stealth
//
//  Created by Lukáš Korba on 15.11.2022.
//

import ComposableArchitecture

extension URIParserClient: DependencyKey {
    public static let liveValue = Self(
        parseAddressOrPaymentUri: { uri, network in
            URIParser().parseAddressOrPaymentUri(from: uri, network: network)
        }
    )
}
