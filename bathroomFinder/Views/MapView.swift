//
//  MapView.swift
//  bathroomFinder
//
//  Created by Sarah Oliver on 12/26/23.
//

import SwiftUI
import MapKit
import FirebaseFirestoreSwift
import Firebase

struct MapView: View {
    // MARK: - Properties
    @EnvironmentObject var locationManager: LocationManager
    @EnvironmentObject var cache: BathroomCache
    @State var bathroom: Bathroom
    
    // Map state
    @State private var mapPosition: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var selectedBathroom: Bathroom?
    @State private var visibleRegion: MKCoordinateRegion?
    
    // Search state
    @State private var searchResults: [MKMapItem] = []
    @State private var searchText = ""
    
    // UI state
    @State private var radiusMiles: Double = 1.0
    @State private var selectedPlace: MKMapItem?
    @State private var navigateToRate = false
    @State private var bathroomToRate = Bathroom()
    @State private var minimumRating: Int = 0
    @State private var showFilterSheet = false
    @State private var showOutOfBoundsAlert = false
    @State private var outOfBoundsPlace: MKMapItem?
    @State private var showSearchBar = false
    @State private var fetchTimer: Timer?
    @State private var isFetching = false
    @State private var pendingRegion: MKCoordinateRegion?
    
    // Limit map panning to ~10 miles from user location
    var mapBounds: MapCameraBounds? {
        guard let location = locationManager.location?.coordinate else { return nil }
        let region = MKCoordinateRegion(center: location, latitudinalMeters: 32000, longitudinalMeters: 32000)
        return MapCameraBounds(centerCoordinateBounds: region, minimumDistance: 500, maximumDistance: 32000)
    }
    
    // MARK: - Computed Properties
    var filteredBathrooms: [Bathroom] {
        var results = cache.bathrooms

        // Only show bathrooms visible on the map
        if let region = visibleRegion {
            let minLat = region.center.latitude - region.span.latitudeDelta / 2
            let maxLat = region.center.latitude + region.span.latitudeDelta / 2
            let minLon = region.center.longitude - region.span.longitudeDelta / 2
            let maxLon = region.center.longitude + region.span.longitudeDelta / 2
            results = results.filter {
                $0.latitude >= minLat && $0.latitude <= maxLat &&
                $0.longitude >= minLon && $0.longitude <= maxLon
            }
        }

        // Apply rating filter
        if minimumRating > 0 {
            results = results.filter { $0.averageRatingValue >= Double(minimumRating) }
        }

        // Cap at 350 closest to map center to prevent crash on zoom-out
        if results.count > 350, let region = visibleRegion {
            let centerLat = region.center.latitude
            let centerLon = region.center.longitude
            results.sort {
                let distA = abs($0.latitude - centerLat) + abs($0.longitude - centerLon)
                let distB = abs($1.latitude - centerLat) + abs($1.longitude - centerLon)
                return distA < distB
            }
            results = Array(results.prefix(350))
        }

        return results
    }
    
    // MARK: - Body
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // --- MAP ---
                Map(position: $mapPosition, bounds: mapBounds) {
                    UserAnnotation()
                    
                    // Toilet icons for rated bathrooms
                    ForEach(filteredBathrooms) { bathroom in
                        Annotation(bathroom.name, coordinate: bathroom.coordinate) {
                            Button {
                                selectedBathroom = bathroom
                            } label: {
                                Image(systemName: "toilet.fill")
                                    .font(.caption2)
                                    .foregroundColor(.blue)
                                    .padding(4)
                                    .background(.white)
                                    .clipShape(Circle())
                                    .shadow(radius: 2)
                            }
                        }
                    }
                    
                    // Search result pins (tappable)
                    ForEach(searchResults, id: \.self) { item in
                        Annotation(item.name ?? "Place", coordinate: item.placemark.coordinate) {
                            Button {
                                selectedPlace = item
                            } label: {
                                Image(systemName: "mappin.and.ellipse")
                                    .font(.caption)
                                    .foregroundColor(.white)
                                    .padding(6)
                                    .background(.blue)
                                    .clipShape(Circle())
                                    .shadow(radius: 2)
                            }
                        }
                    }
                }
                .mapControls {
                    MapUserLocationButton()
                    MapCompass()
                }
                .frame(height: 300)
                .onMapCameraChange(frequency: .onEnd) { context in
                    visibleRegion = context.region
                    debouncedFetch(context.region)
                }
                
                // --- SEARCH BAR (toggleable) ---
                if showSearchBar {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.gray)
                        TextField("Search potential bathrooms nearby...", text: $searchText)
                            .onSubmit { searchNearby() }
                        if !searchText.isEmpty {
                            Button { 
                                searchText = ""
                                searchResults = []
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.gray)
                            }
                        }
                    }
                    .padding(10)
                    .background(Color(.systemGray6))
                    .cornerRadius(10)
                    .padding(.horizontal)
                    .padding(.top, 8)
                    
                    Text("Find places that may have a bathroom you can use (hotels, coffee shops etc) — and give them a rating if they do!")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.horizontal)
                }
                
                // --- RESULTS LIST ---
                List {
                    // Search results section
                    if !searchResults.isEmpty {
                        Section(header: Text("Potential Bathrooms")) {
                            ForEach(searchResults, id: \.self) { item in
                                Button {
                                    if isWithinMapBounds(item.placemark.coordinate) {
                                        mapPosition = .region(MKCoordinateRegion(
                                            center: item.placemark.coordinate,
                                            latitudinalMeters: 500,
                                            longitudinalMeters: 500
                                        ))
                                        selectedPlace = item
                                    } else {
                                        outOfBoundsPlace = item
                                        showOutOfBoundsAlert = true
                                    }
                                } label: {
                                    VStack(alignment: .leading) {
                                        Text(item.name ?? "Unknown")
                                            .font(.headline)
                                            .foregroundColor(.primary)
                                        Text(item.placemark.formattedAddress)
                                            .font(.subheadline)
                                            .foregroundColor(.gray)
                                    }
                                }
                            }
                        }
                    }
                    
                    // Rated bathrooms section
                    Section(header: Text("Bathrooms Nearby")) {
                        if filteredBathrooms.isEmpty {
                            Text("No bathrooms in this area")
                                .foregroundColor(.gray)
                        } else {
                            ForEach(filteredBathrooms) { bathroom in
                                Button {
                                    // Center map on this bathroom
                                    mapPosition = .region(MKCoordinateRegion(
                                        center: bathroom.coordinate,
                                        latitudinalMeters: 500,
                                        longitudinalMeters: 500
                                    ))
                                    // Open the detail sheet
                                    selectedBathroom = bathroom
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading) {
                                            Text(bathroom.name)
                                                .font(.headline)
                                                .foregroundColor(.primary)
                                            Text(bathroom.address)
                                                .font(.subheadline)
                                                .foregroundColor(.gray)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        if bathroom.reviewCountValue > 0 {
                                            HStack(spacing: 2) {
                                                Text(String(format: "%.1f", bathroom.averageRatingValue))
                                                    .font(.headline)
                                                    .bold()
                                                Text("💩")
                                                    .font(.caption)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .listSectionSpacing(0)
            }
            .navigationTitle("Find Bathrooms")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 12) {
                        Button {
                            withAnimation { showSearchBar.toggle() }
                        } label: {
                            Image(systemName: showSearchBar ? "magnifyingglass.circle.fill" : "magnifyingglass.circle")
                        }
                        
                        Button {
                            showFilterSheet = true
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: (minimumRating > 0 || radiusMiles != 1) ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                                if minimumRating > 0 {
                                    Text("\(minimumRating)+💩")
                                        .font(.caption2)
                                }
                            }
                        }
                    }
                }
            }
            // --- PLACE INFO CARD (search result tapped) ---
            .sheet(item: $selectedPlace) { place in
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Spacer()
                        Button {
                            selectedPlace = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title2)
                                .foregroundColor(.gray)
                        }
                    }

                    Text(place.name ?? "Unknown Place")
                        .font(.title2)
                        .bold()

                    Text(place.placemark.formattedAddress)
                        .font(.subheadline)
                        .foregroundColor(.gray)

                    if let phone = place.phoneNumber {
                        Label(phone, systemImage: "phone")
                            .font(.subheadline)
                    }

                    HStack(spacing: 12) {
                        Button {
                            var bathroom = Bathroom()
                            bathroom.name = place.name ?? ""
                            bathroom.address = place.placemark.formattedAddress
                            bathroom.latitude = place.placemark.coordinate.latitude
                            bathroom.longitude = place.placemark.coordinate.longitude
                            bathroomToRate = bathroom
                            selectedPlace = nil
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                                navigateToRate = true
                            }
                        } label: {
                            Label("Add Rating", systemImage: "pencil")
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(.blue)
                                .foregroundColor(.white)
                                .cornerRadius(10)
                        }

                        Button {
                            let mapItem = MKMapItem(placemark: MKPlacemark(coordinate: place.placemark.coordinate))
                            mapItem.name = place.name
                            mapItem.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault])
                        } label: {
                            Label("Directions", systemImage: "arrow.triangle.turn.up.right.circle.fill")
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(.blue)
                                .foregroundColor(.white)
                                .cornerRadius(10)
                        }
                    }
                }
                .padding()
                .frame(maxHeight: .infinity, alignment: .top)
                .presentationDetents([.fraction(0.35)])
            }
            // --- RATED BATHROOM SELECTED (toilet icon tapped) ---
            .sheet(item: $selectedBathroom) { bathroom in
                NavigationStack {
                    BathroomDetailView(bathroom: bathroom, presentedAsSheet: true)
                        .environmentObject(BathroomViewModel())
                        .environmentObject(locationManager)
                }
                .presentationDetents([.medium, .large])
            }
            // --- RATE VIA NAVIGATION ---
            .navigationDestination(isPresented: $navigateToRate) {
                ReviewView(bathroom: bathroomToRate, review: Review(), canDismiss: true)
                    .environmentObject(BathroomViewModel())
            }
            // --- FILTER SHEET ---
            .sheet(isPresented: $showFilterSheet) {
                VStack(spacing: 20) {
                    Text("Filter Bathrooms")
                        .font(.headline)
                    
                    // Minimum rating
                    VStack(spacing: 4) {
                        Text("Minimum Rating")
                            .font(.subheadline)
                            .bold()
                        PoopsSelectionView(rating: $minimumRating)
                        if minimumRating > 0 {
                            Text("Showing \(minimumRating)+ 💩 only")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                    }
                    
                    HStack(spacing: 16) {
                        Button("Clear") {
                            minimumRating = 0
                        }
                        .foregroundColor(.red)
                        
                        Button("Done") {
                            showFilterSheet = false
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding(24)
                .presentationDetents([.height(250)])
            }
            .alert("Too far to show on map", isPresented: $showOutOfBoundsAlert) {
                Button("OK") {
                    selectedPlace = outOfBoundsPlace
                    outOfBoundsPlace = nil
                }
            } message: {
                Text("This place is outside your local area, but feel free to rate it!")
            }
            .onReceive(locationManager.$location.compactMap { $0 }.first()) { location in
                let region = MKCoordinateRegion(center: location.coordinate, latitudinalMeters: 9000, longitudinalMeters: 9000)
                fetchBathroomsInRegion(region)
                cache.lastFetchedRegion = region
            }
            .onReceive(NotificationCenter.default.publisher(for: .reviewSaved)) { _ in
                if let region = visibleRegion {
                    // Force re-fetch to get updated ratings (bypass read limit for this one)
                    cache.lastFetchedRegion = nil
                    let db = Firestore.firestore()
                    let minLat = region.center.latitude - region.span.latitudeDelta / 2
                    let maxLat = region.center.latitude + region.span.latitudeDelta / 2
                    let minLon = region.center.longitude - region.span.longitudeDelta / 2
                    let maxLon = region.center.longitude + region.span.longitudeDelta / 2
                    
                    db.collection("bathrooms")
                        .whereField("latitude", isGreaterThanOrEqualTo: minLat)
                        .whereField("latitude", isLessThanOrEqualTo: maxLat)
                        .getDocuments { snapshot, _ in
                            guard let documents = snapshot?.documents else { return }
                            let results = documents.compactMap { try? $0.data(as: Bathroom.self) }
                                .filter { $0.longitude >= minLon && $0.longitude <= maxLon }
                            DispatchQueue.main.async {
                                cache.refreshAll(with: results)
                            }
                        }
                }
            }
        }
    }
    
    // MARK: - Search
    func searchNearby() {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = searchText
        if let location = locationManager.location?.coordinate {
            request.region = MKCoordinateRegion(
                center: location,
                latitudinalMeters: radiusMiles * 1609.34 * 2,
                longitudinalMeters: radiusMiles * 1609.34 * 2
            )
        }
        
        let search = MKLocalSearch(request: request)
        search.start { response, error in
            guard let response = response else {
                print("Search error: \(error?.localizedDescription ?? "unknown")")
                return
            }
            searchResults = response.mapItems
        }
    }
    
    // MARK: - Debounced Fetch
    func debouncedFetch(_ region: MKCoordinateRegion) {
        fetchTimer?.invalidate()

        if let last = cache.lastFetchedRegion {
            // Skip if new region is fully contained within the last-fetched region
            let lastMinLat = last.center.latitude - last.span.latitudeDelta / 2
            let lastMaxLat = last.center.latitude + last.span.latitudeDelta / 2
            let lastMinLon = last.center.longitude - last.span.longitudeDelta / 2
            let lastMaxLon = last.center.longitude + last.span.longitudeDelta / 2

            let newMinLat = region.center.latitude - region.span.latitudeDelta / 2
            let newMaxLat = region.center.latitude + region.span.latitudeDelta / 2
            let newMinLon = region.center.longitude - region.span.longitudeDelta / 2
            let newMaxLon = region.center.longitude + region.span.longitudeDelta / 2

            if newMinLat >= lastMinLat && newMaxLat <= lastMaxLat &&
               newMinLon >= lastMinLon && newMaxLon <= lastMaxLon {
                return
            }
        }

        fetchTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { _ in
            DispatchQueue.main.async {
                // Fetch 3x the visible region so small pans don't trigger new queries
                let paddedRegion = MKCoordinateRegion(
                    center: region.center,
                    span: MKCoordinateSpan(
                        latitudeDelta: region.span.latitudeDelta * 3,
                        longitudeDelta: region.span.longitudeDelta * 3
                    )
                )
                fetchBathroomsInRegion(paddedRegion)
                cache.lastFetchedRegion = paddedRegion
            }
        }
    }

    // MARK: - Fetch Bathrooms in Visible Region
    func fetchBathroomsInRegion(_ region: MKCoordinateRegion) {
        guard !cache.isAtReadLimit else { return }
        guard !isFetching else {
            pendingRegion = region
            return
        }
        isFetching = true

        let db = Firestore.firestore()

        let minLat = region.center.latitude - region.span.latitudeDelta / 2
        let maxLat = region.center.latitude + region.span.latitudeDelta / 2
        let minLon = region.center.longitude - region.span.longitudeDelta / 2
        let maxLon = region.center.longitude + region.span.longitudeDelta / 2

        db.collection("bathrooms")
            .whereField("latitude", isGreaterThanOrEqualTo: minLat)
            .whereField("latitude", isLessThanOrEqualTo: maxLat)
            .getDocuments { snapshot, error in
                guard let documents = snapshot?.documents else {
                    DispatchQueue.main.async {
                        isFetching = false
                        fetchPendingIfNeeded()
                    }
                    return
                }

                let centerLat = region.center.latitude
                let centerLon = region.center.longitude

                let results = documents.compactMap { try? $0.data(as: Bathroom.self) }
                    .filter { $0.longitude >= minLon && $0.longitude <= maxLon }
                    .sorted { a, b in
                        let distA = abs(a.latitude - centerLat) + abs(a.longitude - centerLon)
                        let distB = abs(b.latitude - centerLat) + abs(b.longitude - centerLon)
                        return distA < distB
                    }

                let newCount = results.filter { b in
                    guard let id = b.id else { return true }
                    return !cache.cachedBathroomIds.contains(id)
                }.count

                DispatchQueue.main.async {
                    cache.countReads(newCount)
                    cache.addBathrooms(results)
                    isFetching = false
                    fetchPendingIfNeeded()
                }
            }
    }

    func isWithinMapBounds(_ coordinate: CLLocationCoordinate2D) -> Bool {
        guard let location = locationManager.location?.coordinate else { return true }
        let latDiff = abs(coordinate.latitude - location.latitude)
        let lonDiff = abs(coordinate.longitude - location.longitude)
        // ~16km in degrees (~0.145 lat, ~0.18 lon at mid-latitudes)
        return latDiff < 0.145 && lonDiff < 0.18
    }

    func fetchPendingIfNeeded() {
        if let region = pendingRegion {
            pendingRegion = nil
            cache.lastFetchedRegion = region
            fetchBathroomsInRegion(region)
        }
    }
    
}

// MARK: - MKMapItem Identifiable
extension MKMapItem: @retroactive Identifiable {
    public var id: String {
        "\(placemark.coordinate.latitude),\(placemark.coordinate.longitude),\(name ?? "")"
    }
}

// MARK: - CLPlacemark helper
extension CLPlacemark {
    var formattedAddress: String {
        var result = ""
        if let number = subThoroughfare { result += number + " " }
        if let street = thoroughfare { result += street }
        if let city = locality {
            result = result.isEmpty ? city : result + ", " + city
        }
        if let state = administrativeArea {
            result = result.isEmpty ? state : result + ", " + state
        }
        return result.isEmpty ? "No address available" : result
    }
}

// MARK: - Preview
#Preview {
    NavigationStack {
        MapView(bathroom: Bathroom())
            .environmentObject(LocationManager())
    }
}
