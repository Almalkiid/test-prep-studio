/// A small made-up question bank, to try the app with.
enum Sample {
    static let name = "Sample"
    static let questions: [Question] = [
        q(1, "Earth and space", "Planets", "Which planet is closest to the Sun?", ["Venus","Mercury","Mars","Earth"], 1, "Mercury orbits closest to the Sun, at about 58 million kilometres."),
        q(2, "Earth and space", "Planets", "Which planet is the largest in the solar system?", ["Saturn","Neptune","Jupiter","Earth"], 2, "Jupiter is wider than eleven Earths side by side."),
        q(3, "Earth and space", "Oceans", "Which is the largest ocean?", ["Atlantic","Pacific","Indian","Arctic"], 1, "The Pacific covers about a third of the Earth's surface."),
        q(4, "Earth and space", "Oceans", "What mainly causes the tides?", ["The wind","The Moon's gravity","Volcanoes under the sea","Rivers"], 1, "The Moon pulls on the oceans. The Sun adds a smaller pull."),
        q(5, "Earth and space", "Weather", "What does a barometer measure?", ["Temperature","Wind speed","Air pressure","Rainfall"], 2, "Falling air pressure often means that bad weather is on its way."),
        q(6, "Earth and space", "Weather", "What are clouds made of?", ["Smoke","Tiny drops of water or ice","Dust only","Pure oxygen"], 1, "Water vapour cools as it rises, and turns into droplets or ice crystals."),
        q(7, "Numbers", "Fractions", "What is one half of one quarter?", ["One sixth","One eighth","Three quarters","One tenth"], 1, "Multiply the two: 1/2 x 1/4 = 1/8."),
        q(8, "Numbers", "Fractions", "Which is the largest?", ["2/3","3/5","5/8","1/2"], 0, "As decimals they are 0.667, 0.6, 0.625 and 0.5."),
        q(9, "Numbers", "Percentages", "A price of 80 rises by 25%. What is it now?", ["85","100","105","90"], 1, "A quarter of 80 is 20, and 80 + 20 = 100."),
        q(10, "Numbers", "Percentages", "A price falls by 50%, then rises by 50%. How does it compare with the start?", ["The same","Higher","25% lower","50% lower"], 2, "100 falls to 50, and half of 50 is 25, so it ends at 75."),
        q(11, "Numbers", "Averages", "What is the median of 3, 9, 4, 7 and 20?", ["7","9","8.6","4"], 0, "In order they are 3, 4, 7, 9 and 20. The middle one is 7."),
        q(12, "Numbers", "Averages", "Which average changes most when one value is very large?", ["Median","Mean","Mode","None of them"], 1, "The mean uses every value, so one very large value pulls it up."),
    ]

    private static func q(_ n: Int, _ section: String, _ topic: String, _ text: String, _ options: [String], _ answer: Int, _ explanation: String) -> Question {
        Question(id: "sample \(n)", section: section, topic: topic, unit: section, text: text, options: options, answer: answer, explanation: explanation)
    }
}
