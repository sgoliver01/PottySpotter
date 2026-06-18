//
//  BathroomCache.swift
//  bathroomFinder
//

import Foundation
import MapKit

class BathroomCache: ObservableObject {
    @Published var bathrooms: [Bathroom] = []
    @Published var sessionReads: Int = 0
    var cachedBathroomIds: Set<String> = []
    var lastFetchedRegion: MKCoordinateRegion?
    
    let maxSessionReads = 2000

    var isAtReadLimit: Bool {
        sessionReads >= maxSessionReads
    }

    func addBathrooms(_ newBathrooms: [Bathroom]) {
        for bathroom in newBathrooms {
            if let id = bathroom.id, !cachedBathroomIds.contains(id) {
                cachedBathroomIds.insert(id)
                bathrooms.append(bathroom)
            }
        }
    }
    
    func refreshAll(with newBathrooms: [Bathroom]) {
        bathrooms = []
        cachedBathroomIds = []
        addBathrooms(newBathrooms)
    }
    
    func countReads(_ count: Int) {
        sessionReads += count
    }
}
