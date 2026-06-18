//
//  HomeView.swift
//  bathroomFinder
//
//  Created by Sarah Oliver on 12/22/23.
//

import SwiftUI
import MapKit
import Firebase


struct HomeView: View {
    @Binding var selectedTab: Int
    
    var body: some View {
        
        NavigationStack {
            ZStack {
                Map(initialPosition: .userLocation(fallback: .automatic))
                    .mapControls { MapUserLocationButton() }
                    .ignoresSafeArea()
                
                VStack {
                    Text("🚽 Spot A Pot")
                        .font(.system(size: 28, weight: .black, design: .rounded))
                        .foregroundColor(.blue.opacity(0.7))
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(.white.opacity(0.9))
                        .cornerRadius(12)
                        .padding(.top, 60)
                    
                    Spacer()
                    
                    Button {
                        selectedTab = 1
                    } label: {
                        HStack {
                            Image(systemName: "magnifyingglass")
                            Text("Search nearby bathrooms")
                        }
                        .font(.title3)
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue.opacity(0.7))
                        .cornerRadius(16)
                        .shadow(color: .black.opacity(0.3), radius: 6, x: 0, y: 3)
                    }
                    .padding(.horizontal, 40)
                    
                    SpotAPotShareLink {
                        HStack {
                            Image(systemName: "square.and.arrow.up")
                            Text("Share app with a friend")
                        }
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundColor(.blue.opacity(0.7))
                        .padding(.vertical, 10)
                        .padding(.horizontal, 20)
                        .background(.white.opacity(0.9))
                        .cornerRadius(12)
                    }
                    .padding(.bottom, 60)
                }
            }
        }
    }
}

struct HomeView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            HomeView(selectedTab: .constant(0))
                .environmentObject(LocationManager())
        }
    }
}

