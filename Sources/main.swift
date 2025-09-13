import Foundation

struct CreateGameResponse: Codable {
    let game_id: String
}

struct GuessResponse: Codable {
    let black: Int
    let white: Int
}

struct ErrorResponse: Codable {
    let error: String
}

class NetworkManager {
    private let baseURL = "https://mastermind.darkube.app"
    
    enum APIError: Error {
        case curlFailed
        case invalidResponse
        case serverError(String)
        case decodingError
    }
    
    private func executeCurl(_ arguments: [String]) -> (data: Data?, success: Bool) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "C:\\Windows\\System32\\curl.exe")
        process.arguments = arguments
        
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        
        do {
            try process.run()
            process.waitUntilExit()
            
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return (data: data, success: process.terminationStatus == 0)
        } catch {
            return (data: nil, success: false)
        }
    }
    
    func createGame() throws -> String {
        let arguments = [
            "-X", "POST",
            "-H", "Content-Type: application/json",
            "-s",
            "\(baseURL)/game"
        ]
        
        let result = executeCurl(arguments)
        
        guard result.success, let data = result.data else {
            throw APIError.curlFailed
        }
        
        do {
            let response = try JSONDecoder().decode(CreateGameResponse.self, from: data)
            return response.game_id
        } catch {
            if let errorResponse = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
                throw APIError.serverError(errorResponse.error)
            }
            throw APIError.decodingError
        }
    }
    
    func makeGuess(gameId: String, guess: String) throws -> GuessResponse {
        let jsonBody = """
        {"game_id": "\(gameId)", "guess": "\(guess)"}
        """
        
        let arguments = [
            "-X", "POST",
            "-H", "Content-Type: application/json",
            "-d", jsonBody,
            "-s",
            "\(baseURL)/guess"
        ]
        
        let result = executeCurl(arguments)
        
        guard result.success, let data = result.data else {
            throw APIError.curlFailed
        }
        
        do {
            return try JSONDecoder().decode(GuessResponse.self, from: data)
        } catch {
            if let errorResponse = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
                throw APIError.serverError(errorResponse.error)
            }
            throw APIError.decodingError
        }
    }
    
    func deleteGame(gameId: String) throws {
        let arguments = [
            "-X", "DELETE",
            "-s",
            "\(baseURL)/game/\(gameId)"
        ]
        
        let result = executeCurl(arguments)
        
        if !result.success {
            throw APIError.curlFailed
        }
    }
}

class MastermindGame {
    private let networkManager = NetworkManager()
    private var gameId: String?
    private var guessCount = 0
    private let maxGuesses = 10
    
    func start() {
        print("🎯 Welcome to Mastermind!")
        print("═══════════════════════════")
        print("Rules:")
        print("• Guess a 4-digit code (each digit 1-6)")
        print("• B = Black peg (correct digit in correct position)")
        print("• W = White peg (correct digit in wrong position)")
        print("• Type 'exit' to quit at any time")
        print("• You have \(maxGuesses) attempts to crack the code!")
        print("═══════════════════════════\n")
        
        do {
            print("🔄 Starting new game...")
            gameId = try networkManager.createGame()
            print("✅ Game created! Game ID: \(gameId!)\n")
            
            gameLoop()
            
        } catch {
            print("❌ Failed to start game: \(handleError(error))")
        }
    }
    
    private func gameLoop() {
        while guessCount < maxGuesses {
            print("Attempt \(guessCount + 1)/\(maxGuesses)")
            print("Enter your 4-digit guess (1-6): ", terminator: "")
            
            guard let input = readLine()?.trimmingCharacters(in: .whitespacesAndNewlines) else {
                continue
            }
            
            if input.lowercased() == "exit" {
                exitGame()
                return
            }
            
            if !isValidGuess(input) {
                print("❌ Invalid guess! Please enter exactly 4 digits (1-6)\n")
                continue
            }
            
            do {
                let response = try networkManager.makeGuess(gameId: gameId!, guess: input)
                guessCount += 1
                
                print("Result: ", terminator: "")
                let blacks = String(repeating: "B", count: response.black)
                let whites = String(repeating: "W", count: response.white)
                let result = blacks + whites
                
                if result.isEmpty {
                    print("No matches")
                } else {
                    print(result)
                }
                
                if response.black == 4 {
                    print("\n🎉 Congratulations! You cracked the code in \(guessCount) attempts!")
                    exitGame()
                    return
                }
                
                print("")
                
            } catch {
                print("❌ Error making guess: \(handleError(error))\n")
            }
        }
        
        print("💀 Game Over! You've used all \(maxGuesses) attempts.")
        print("Better luck next time!")
        exitGame()
    }
    
    private func isValidGuess(_ guess: String) -> Bool {
        guard guess.count == 4 else { return false }
        
        for char in guess {
            guard let digit = Int(String(char)), digit >= 1 && digit <= 6 else {
                return false
            }
        }
        
        return true
    }
    
    private func exitGame() {
        if let gameId = gameId {
            print("🧹 Cleaning up game...")
            do {
                try networkManager.deleteGame(gameId: gameId)
                print("✅ Game deleted successfully")
            } catch {
                print("⚠️  Warning: Failed to delete game: \(handleError(error))")
            }
        }
        print("👋 Thanks for playing Mastermind!")
    }
    
    private func handleError(_ error: Error) -> String {
        if let apiError = error as? NetworkManager.APIError {
            switch apiError {
            case .curlFailed:
                return "Network request failed"
            case .invalidResponse:
                return "Invalid response from server"
            case .serverError(let message):
                return "Server error: \(message)"
            case .decodingError:
                return "Failed to decode server response"
            }
        }
        return error.localizedDescription
    }
}

@main
struct MastermindApp {
    static func main() {
        let game = MastermindGame()
        game.start()
    }
}
