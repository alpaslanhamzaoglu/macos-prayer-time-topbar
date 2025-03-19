//
//  prayertimeApp.swift
//  prayertime
//
//  Created by Alpaslan Hamzaoglu on 19.03.2025.
//

import SwiftUI

@main
struct prayertimeApp: App {
    let persistenceController = PersistenceController.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
        }
    }
}
