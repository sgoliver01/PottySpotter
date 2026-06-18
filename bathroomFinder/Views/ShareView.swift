//
//  ShareView.swift
//  bathroomFinder
//

import SwiftUI

struct SpotAPotShareLink<Label: View>: View {
    let label: () -> Label

    private let shareURL = URL(string: "https://apps.apple.com/us/app/spot-a-pot/id6768699993")!
    private let shareMessage = "Hey! Check out Spot A Pot 🚽💩 — it helps you find and rate bathrooms nearby."

    var body: some View {
        ShareLink(item: shareURL, message: Text(shareMessage), label: label)
    }
}
