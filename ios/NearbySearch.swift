import Foundation
import MapKit

class NearbySearch {
    static func search(query: String, limit: Int, completion: @escaping ([[String: Any]]) -> Void) {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query  // e.g., "cannabis dispensary 89109"

        let search = MKLocalSearch(request: request)
        search.start { (response, error) in
            guard error == nil, let items = response?.mapItems else {
                completion([])
                return
            }

            let limited = items.prefix(limit)
            let out: [[String: Any]] = limited.map { mi in
                let name = mi.name ?? "Unknown"
                let addr = [
                    mi.placemark.subThoroughfare,
                    mi.placemark.thoroughfare,
                    mi.placemark.locality,
                    mi.placemark.administrativeArea,
                    mi.placemark.postalCode
                ]
                .compactMap { $0 }
                .joined(separator: " ")

                return [
                    "id": "\(name)-\(mi.placemark.coordinate.latitude)-\(mi.placemark.coordinate.longitude)",
                    "name": name,
                    "address": addr,
                    "lat": mi.placemark.coordinate.latitude,
                    "lng": mi.placemark.coordinate.longitude,
                    "phone": mi.phoneNumber ?? "",
                    "url": mi.url?.absoluteString ?? ""
                ]
            }
            completion(out)
        }
    }
}
