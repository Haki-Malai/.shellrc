// The shell suite runs these in memory alongside the command's profile transformations.
let face = NSFont(name: "Menlo-Bold", size: 11)!
let originalFont = try NSKeyedArchiver.archivedData(withRootObject: face, requiringSecureCoding: true)
let input: [String: Profile] = [
    "Custom": ["Font": originalFont, "name": "Custom", "FontWidthSpacing": 1.15],
    "Inherited": [:]
]
let terminal = try terminalProfiles(input)
let resizedData = terminal["Custom"]!["Font"] as! Data
let resizedFace = try NSKeyedUnarchiver.unarchivedObject(ofClass: NSFont.self, from: resizedData)!
precondition(resizedFace.fontName == face.fontName && resizedFace.pointSize == 14)
precondition(terminal["Custom"]!["FontWidthSpacing"] as? Double == 1.15)
let inheritedData = terminal["Inherited"]!["Font"] as! Data
let inheritedFace = try NSKeyedUnarchiver.unarchivedObject(ofClass: NSFont.self, from: inheritedData)!
precondition(inheritedFace.pointSize == 14)
let secondPass = try terminalProfiles(terminal)
precondition((terminal as NSDictionary).isEqual(secondPass))
do {
    _ = try terminalProfiles(["Broken": ["Font": "unexpected format"]])
    fatalError("Expected malformed font data to be rejected")
} catch is FontError {}

let iterm = try itermProfiles([
    ["Name": "Work", "Normal Font": "My Regular Font 11.5", "Non Ascii Font": "Monaco 16", "Use Non-ASCII Font": false],
    ["Name": "Default", "Normal Font": "Menlo 14"]
], defaults: ["Non Ascii Font": "Osaka-Mono 12"])
precondition(iterm[0]["Normal Font"] as? String == "My Regular Font 14")
precondition(iterm[0]["Non Ascii Font"] as? String == "Monaco 14")
precondition(iterm[0]["Use Non-ASCII Font"] as? Bool == false)
precondition(iterm[1]["Non Ascii Font"] as? String == "Osaka-Mono 14")
let itermSecondPass = try itermProfiles(iterm, defaults: [:])
precondition((iterm as NSArray).isEqual(itermSecondPass))
