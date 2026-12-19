//
//  TrameKukirin.swift
//  O.V.E.R. Scooter
//
//  Construction, vérification et découpage des messages échangés avec le tableau de bord.
//

import Foundation

/// Trames binaires du protocole imoogoo : [AA] [op] [arguments…] [XOR] [BB]
/// XOR = ou-exclusif de tous les octets, du AA jusqu'au dernier octet de charge utile.
enum TrameKukirin {
    static let debut: UInt8 = 0xAA
    static let fin: UInt8 = 0xBB

    static func sommeXor<S: Sequence>(_ octets: S) -> UInt8 where S.Element == UInt8 {
        octets.reduce(0) { $0 ^ $1 }
    }

    /// Encadre une charge utile (op + arguments) : AA … XOR BB
    static func construire(_ charge: [UInt8]) -> Data {
        var octets: [UInt8] = [debut] + charge
        octets.append(sommeXor(octets))
        octets.append(fin)
        return Data(octets)
    }

    static func estValide(_ trame: [UInt8]) -> Bool {
        guard trame.count >= 5, trame.first == debut, trame.last == fin else { return false }
        return sommeXor(trame.dropLast(2)) == trame[trame.count - 2]
    }

    /// Commande texte (GETDEVID, +VER?, +SPDLT=25…) envoyée telle quelle en UTF-8
    static func texte(_ commande: String) -> Data {
        Data(commande.utf8)
    }

    /// Lit « AA 07 06 01 », « aa070601 » ou « AA:07:06:01 » ; un demi-octet orphelin est ignoré
    static func octetsDepuisHex(_ saisie: String) -> [UInt8] {
        let chiffres = Array(saisie.filter { $0.isHexDigit })
        var octets: [UInt8] = []
        var i = 0
        while i + 1 < chiffres.count {
            if let octet = UInt8(String(chiffres[i...i + 1]), radix: 16) {
                octets.append(octet)
            }
            i += 2
        }
        return octets
    }

    /// Contrôle du constructeur avec des trames relevées dans l'app officielle
    static let autoTestReussi: Bool = {
        construire([0x07, 0x06, 0x01]) == Data([0xAA, 0x07, 0x06, 0x01, 0xAA, 0xBB])        // phare allumé
            && construire([0x07, 0x06, 0x00]) == Data([0xAA, 0x07, 0x06, 0x00, 0xAB, 0xBB])  // phare éteint
            && construire([0x19, 0x06, 0x00]) == Data([0xAA, 0x19, 0x06, 0x00, 0xB5, 0xBB])  // unité
            && construire([0x03, 0x04, 0x01, 0x88, 0x01, 0x00])
                == Data([0xAA, 0x03, 0x04, 0x01, 0x88, 0x01, 0x00, 0x25, 0xBB])                // vitesse 1
    }()
}

extension Data {
    /// « AA 07 06 01 AA BB »
    var hex: String {
        map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}

/// Message reconstitué à partir du flux de notifications
enum MessageRecu {
    case trame([UInt8])
    case texte(String)
}

/// Le tableau de bord mélange trames binaires et réponses texte sur la même caractéristique,
/// et une trame peut arriver en plusieurs morceaux : ce tampon remet tout en ordre.
struct TamponReception {
    private var tampon: [UInt8] = []

    mutating func vider() {
        tampon.removeAll()
    }

    mutating func ajouter(_ donnees: Data) -> [MessageRecu] {
        tampon.append(contentsOf: donnees)
        var messages: [MessageRecu] = []
        var garde = 0

        while !tampon.isEmpty && garde < 256 {
            garde += 1
            let premier = tampon[0]

            if premier == TrameKukirin.debut {
                if let finTrame = chercherFinTrame() {
                    messages.append(.trame(Array(tampon[0...finTrame])))
                    tampon.removeFirst(finTrame + 1)
                } else if tampon.count > 80 {
                    tampon.removeFirst()        // déchet : on avance d'un octet
                } else {
                    break                       // trame incomplète : on attend la suite
                }
            } else if estImprimable(premier) {
                var i = 0
                while i < tampon.count, tampon[i] != TrameKukirin.debut,
                      estImprimable(tampon[i]) || tampon[i] == 0x0D || tampon[i] == 0x0A {
                    i += 1
                }
                let morceau = Array(tampon[0..<i])
                tampon.removeFirst(i)
                let texte = String(decoding: morceau, as: UTF8.self)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !texte.isEmpty {
                    messages.append(.texte(texte))
                }
            } else {
                tampon.removeFirst()
            }
        }
        return messages
    }

    /// Plus petite position de BB dont le XOR qui la précède est cohérent
    private func chercherFinTrame() -> Int? {
        guard tampon.count >= 5 else { return nil }
        for position in 4..<tampon.count where tampon[position] == TrameKukirin.fin {
            if TrameKukirin.sommeXor(tampon[0..<(position - 1)]) == tampon[position - 1] {
                return position
            }
        }
        return nil
    }

    private func estImprimable(_ octet: UInt8) -> Bool {
        octet >= 0x20 && octet < 0x7F
    }
}
