//
//  NHPageIndicator.swift
//
//
//  Created by Matthew Watt on 8/9/23.
//

import SwiftUI

public protocol NHPage: Hashable, CaseIterable where AllCases == [Self] {}

public struct NHPageIndicator<Page: NHPage>: View where Page.AllCases == [Page] {
    let selection: Binding<Page>

    public init(selection: Binding<Page>) {
        self.selection = selection
    }

    public var body: some View {
        HStack {
            ForEach(Page.allCases, id: \.self) { page in
                PageDot(isOpen: page == selection.wrappedValue)
            }
        }
    }
}
