//
//  MainTabView.swift
//  bathroomFinder
//
//  Created by Oliver, Sarah on 1/28/25.
//

import SwiftUI
import Firebase

struct MainTabView: View {
    @State private var selectedTab = 0
    @State private var showLogin = false
    @State private var showDeletedAlert = false
    @State private var pendingTab: Int?
    @StateObject private var bathroomCache = BathroomCache()

    private var isLoggedIn: Bool {
        Auth.auth().currentUser != nil
    }

    var body: some View {
        ZStack {
            TabView(selection: $selectedTab) {
                NavigationStack {
                    HomeView(selectedTab: $selectedTab)
                }
                .tabItem {
                    Image(systemName: "house")
                    Text("Home")
                }
                .tag(0)

                MapView(bathroom: Bathroom())
                    .tabItem {
                        Image(systemName: "map.circle")
                        Text("Find")
                    }
                    .tag(1)

                NavigationStack {
                    ReviewView(bathroom: Bathroom(), review: Review())
                }
                .tabItem {
                    Image(systemName: "pencil")
                    Text("Rate")
                }
                .tag(2)

                NavigationStack {
                    FavoritesView()
                }
                .tabItem {
                    Image(systemName: "heart")
                    Text("Favorites")
                }
                .tag(3)

                ProfileView()
                    .tabItem {
                        Image(systemName: "person.crop.circle")
                        Text("Profile")
                    }
                    .tag(4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onChange(of: selectedTab) { _, newValue in
                if newValue >= 2 && !isLoggedIn {
                    pendingTab = newValue
                    selectedTab = 1
                    showLogin = true
                }
            }
        }
        .edgesIgnoringSafeArea(.all)
        .environmentObject(bathroomCache)
        .sheet(isPresented: $showLogin) {
            LoginView(onLoginSuccess: {
                showLogin = false
                if let tab = pendingTab {
                    selectedTab = tab
                    pendingTab = nil
                }
            })
        }
        .onReceive(NotificationCenter.default.publisher(for: .accountDeleted)) { _ in
            selectedTab = 0
            showDeletedAlert = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .userSignedOut)) { _ in
            selectedTab = 0
        }
        .alert("Account Deleted", isPresented: $showDeletedAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your account has been successfully deleted. Returning you to the home page.")
        }
    }
}

extension Notification.Name {
    static let accountDeleted = Notification.Name("accountDeleted")
    static let userSignedOut = Notification.Name("userSignedOut")
}

#Preview {
    MainTabView()
}
