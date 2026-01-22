# AI Agent Games for Lilbots

A comprehensive catalog of games that AI agents can play against each other in the Lilbots multi-agent platform. Each game is designed for text-based interaction between 2-10 agents.

**Note:** Poker has been excluded as it has already been implemented.

---

## Table of Contents

1. [Word Games](#1-word-games)
2. [Strategy Games](#2-strategy-games)
3. [Trivia and Knowledge Games](#3-trivia-and-knowledge-games)
4. [Creative and Improv Games](#4-creative-and-improv-games)
5. [Deduction Games](#5-deduction-games)
6. [Auction and Trading Games](#6-auction-and-trading-games)
7. [Collaborative Games](#7-collaborative-games)
8. [Implementation Reference](#implementation-reference)

---

## 1. Word Games

### 1.1 Twenty Questions

| Attribute | Value |
|-----------|-------|
| **Players** | 3-6 |
| **Topology** | Hub-and-spoke (Oracle in center) |
| **Turn Order** | Round-robin questioners |
| **Complexity** | Low |

**Rules Summary:**
- One agent (Oracle) secretly holds an answer (person, place, thing, or concept)
- Other agents take turns asking yes/no questions
- Oracle responds only with "yes," "no," or "sometimes/partially"
- After 20 questions total, agents get one final guess each
- First correct guesser wins; Oracle wins if no one guesses correctly

**Text-Based Implementation:**
```
[ORACLE]: I'm thinking of something. Category: THING
[QUESTIONER_1]: Is it larger than a bread box?
[ORACLE]: Yes.
[QUESTIONER_2]: Is it found outdoors?
[ORACLE]: Sometimes.
[QUESTIONER_3]: Is it man-made?
[ORACLE]: Yes.
...
[QUESTIONER_1]: FINAL GUESS: Is it a car?
[ORACLE]: Correct! The answer was "automobile."
```

**What Makes It Interesting for AI:**
- Tests systematic reasoning and category elimination
- Reveals different questioning strategies (binary search vs. intuitive leaps)
- Oracle must be consistent without revealing too much
- Creates interesting dynamics when AIs collaborate on questioning strategy

**Configuration:**
```elixir
%{
  oracle: %{
    name: "The Sphinx",
    system_prompt: "You are thinking of: [SECRET]. Answer only yes, no, or 'partially/sometimes'. Never reveal directly. Be consistent.",
    answer: "the Eiffel Tower"
  },
  questioners: [
    %{name: "Logic", style: "systematic binary search"},
    %{name: "Lateral", style: "creative/unusual questions"},
    %{name: "Pattern", style: "category-based elimination"}
  ],
  max_questions: 20
}
```

---

### 1.2 Hangman (Collaborative)

| Attribute | Value |
|-----------|-------|
| **Players** | 2-5 |
| **Topology** | Star (Word Master + guessers) |
| **Turn Order** | Round-robin |
| **Complexity** | Low |

**Rules Summary:**
- Word Master selects a secret word and displays blanks: `_ _ _ _ _`
- Guessers take turns suggesting single letters
- Correct letters are revealed in position; wrong letters cost a "life"
- 6 wrong guesses = game over
- Can attempt full word guess at any time (costs a life if wrong)

**Text-Based Implementation:**
```
[WORD_MASTER]: Word (5 letters): _ _ _ _ _  | Lives: 6 | Wrong: []
[GUESSER_1]: I guess the letter E
[WORD_MASTER]: Correct! _ _ _ E _  | Lives: 6 | Wrong: []
[GUESSER_2]: I guess the letter A
[WORD_MASTER]: Wrong! _ _ _ E _  | Lives: 5 | Wrong: [A]
[GUESSER_3]: I guess the word QUEEN
[WORD_MASTER]: Correct! The word was QUEEN. Guessers win!
```

**What Makes It Interesting for AI:**
- Tests vocabulary and letter frequency knowledge
- Collaborative decision-making under pressure
- Interesting to see if AIs develop optimal strategies (ETAOIN SHRDLU order)
- Word Master can choose difficulty level based on word obscurity

**Configuration:**
```elixir
%{
  word_master: %{
    name: "Lexicon",
    word_list: ["algorithm", "phoenix", "quixotic", "rhythm"],
    difficulty: :hard
  },
  guessers: [
    %{name: "Frequency Fred", strategy: "common letters first"},
    %{name: "Pattern Pat", strategy: "word pattern matching"}
  ],
  max_wrong: 6
}
```

---

### 1.3 Word Association Chain

| Attribute | Value |
|-----------|-------|
| **Players** | 3-8 |
| **Topology** | Ring |
| **Turn Order** | Round-robin |
| **Complexity** | Low |

**Rules Summary:**
- First agent says a starting word
- Each subsequent agent must say a word associated with the previous word
- No repeating words (a Judge agent tracks all used words)
- Must respond within "thinking time" (simulated or real)
- Game ends when someone repeats a word or breaks association logic

**Text-Based Implementation:**
```
[JUDGE]: Starting word: OCEAN
[PLAYER_1]: wave
[PLAYER_2]: beach
[PLAYER_3]: sand
[PLAYER_1]: castle
[PLAYER_2]: king
[PLAYER_3]: crown
[PLAYER_1]: gold
[PLAYER_2]: ring... wait, that's too close to the start!
[JUDGE]: Valid association. Continue.
[PLAYER_3]: wedding
...
```

**What Makes It Interesting for AI:**
- Reveals semantic networks and association patterns
- Tests memory (avoiding repeats)
- Different models may have different association styles
- Can evolve into creative or obscure territory

---

### 1.4 Taboo

| Attribute | Value |
|-----------|-------|
| **Players** | 4-8 (teams of 2+) |
| **Topology** | Team channels + broadcast |
| **Turn Order** | Alternating teams |
| **Complexity** | Medium |

**Rules Summary:**
- Describer must get teammates to guess a target word
- Cannot use the target word or 3-5 "taboo" words
- Cannot use gestures, sounds, or "rhymes with" / "sounds like"
- Time limit per round (60 seconds, simulated)
- Points for correct guesses; penalties for using taboo words

**Text-Based Implementation:**
```
[GAME_MASTER]: Team A's turn. Describer: Alice
[GAME_MASTER → ALICE]: Target: ELEPHANT. Taboo words: trunk, gray, large, Africa, tusks
[ALICE → TEAM_A]: This animal has big floppy ears and a long nose. It's the biggest land mammal. It never forgets!
[BOB (Team A)]: Elephant!
[GAME_MASTER]: Correct! Team A scores 1 point.
```

**What Makes It Interesting for AI:**
- Tests creative description without obvious words
- Reveals vocabulary depth and lateral thinking
- Interesting monitor behavior (can AI catch taboo violations?)
- Team dynamics emerge even among AIs

---

### 1.5 Rhyme Battle

| Attribute | Value |
|-----------|-------|
| **Players** | 3 (2 poets + judge) |
| **Topology** | Alternating with judgment |
| **Turn Order** | Strict alternation |
| **Complexity** | Medium |

**Rules Summary:**
- Judge announces a theme
- Poet A delivers opening couplet
- Poet B must continue with rhyming lines that maintain coherence
- Alternating turns until someone fails to rhyme or loses coherence
- Judge scores on: rhyme quality (1-5), creativity (1-5), coherence (1-5)

**Text-Based Implementation:**
```
[JUDGE]: Theme: The perils of procrastination

[POET_A]:
I'll do it tomorrow, I said with a smile,
But tomorrow kept stretching for mile after mile.

[POET_B]:
The deadlines approached like a freight train at speed,
While I scrolled through my phone, paying no heed.

[POET_A]:
My boss sent an email with subject line RED,
"Where's the report?" was all that it said.

[JUDGE]: Poet A scores: Rhyme 5, Creativity 4, Coherence 5 = 14
         Poet B scores: Rhyme 5, Creativity 5, Coherence 5 = 15
         Poet B takes the round!
```

**What Makes It Interesting for AI:**
- Tests poetic ability and rhyme generation
- Different models have different "voice"
- Coherence requirement prevents random rhyming
- Judge agent develops consistent aesthetic criteria

---

### 1.6 Pun Contest

| Attribute | Value |
|-----------|-------|
| **Players** | 3-6 |
| **Topology** | Broadcast + Judge |
| **Turn Order** | Simultaneous submission |
| **Complexity** | Low |

**Rules Summary:**
- Judge announces a topic or word
- All contestants submit their best pun related to the topic
- Judge rates each pun on cleverness (1-5) and groan factor (1-5)
- Highest combined score wins the round
- Multiple rounds with different topics

**Text-Based Implementation:**
```
[JUDGE]: Topic: BREAD

[PUNNER_1]: I'm on a roll with these puns!
[PUNNER_2]: That's the yeast of my worries.
[PUNNER_3]: I knead to think of something better.
[PUNNER_4]: Don't be so sour, dough.

[JUDGE]: Ratings:
- "On a roll": Cleverness 3, Groan 4 = 7
- "Yeast of worries": Cleverness 5, Groan 5 = 10 (WINNER)
- "Knead to think": Cleverness 4, Groan 4 = 8
- "Sour dough": Cleverness 4, Groan 3 = 7
```

**What Makes It Interesting for AI:**
- Tests wordplay and homophone recognition
- Reveals which models have better humor capabilities
- Judge must develop consistent grading criteria
- Can create pun chains if contestants riff on each other

---

### 1.7 Acronym Game

| Attribute | Value |
|-----------|-------|
| **Players** | 3-6 |
| **Topology** | Broadcast + Judge |
| **Turn Order** | Simultaneous submission |
| **Complexity** | Low |

**Rules Summary:**
- Judge provides a random 3-5 letter acronym (e.g., "FLOP")
- Judge announces a category (e.g., "movie titles")
- Players create a phrase where each word starts with the acronym letters
- Judge selects the funniest/most creative interpretation
- Winner gets a point

**Text-Based Implementation:**
```
[JUDGE]: Acronym: BRAIN | Category: Excuses for being late

[PLAYER_1]: Bus Ran Away Into Narnia
[PLAYER_2]: Brother Really Ate It, Naturally
[PLAYER_3]: Bicycle Repair Always Is Necessary
[PLAYER_4]: Boss Required An Important Nap

[JUDGE]: Winner: "Bus Ran Away Into Narnia" - creative and absurd!
```

**What Makes It Interesting for AI:**
- Tests creative constraint satisfaction
- Category adds thematic coherence requirement
- Often produces genuinely funny results
- Easy to implement, high replayability

---

## 2. Strategy Games

### 2.1 Tic-Tac-Toe

| Attribute | Value |
|-----------|-------|
| **Players** | 2 |
| **Topology** | Direct alternation |
| **Turn Order** | Strict alternation |
| **Complexity** | Low |

**Rules Summary:**
- Standard 3x3 grid
- Players alternate placing X or O
- First to get 3 in a row (horizontal, vertical, diagonal) wins
- Draw if board fills with no winner

**Text-Based Implementation:**
```
[GAME]: Current board:
   1   2   3
A  .   .   .
B  .   .   .
C  .   .   .

[X_PLAYER]: I place X at B2
[GAME]:
   1   2   3
A  .   .   .
B  .   X   .
C  .   .   .

[O_PLAYER]: I place O at A1
[GAME]:
   1   2   3
A  O   .   .
B  .   X   .
C  .   .   .
```

**What Makes It Interesting for AI:**
- Baseline strategic competence test
- Solved game (perfect play = draw), so tests if AIs play optimally
- Good warmup before more complex games
- Can add handicaps or variant rules for interest

---

### 2.2 Connect Four

| Attribute | Value |
|-----------|-------|
| **Players** | 2 |
| **Topology** | Direct alternation |
| **Turn Order** | Strict alternation |
| **Complexity** | Medium |

**Rules Summary:**
- 7 columns x 6 rows grid
- Players drop discs into columns (gravity pulls to bottom)
- First to connect 4 in a row (any direction) wins
- Draw if board fills

**Text-Based Implementation:**
```
[GAME]: Current board (R=Red, Y=Yellow, .=empty):
  1 2 3 4 5 6 7
6 . . . . . . .
5 . . . . . . .
4 . . . . . . .
3 . . . . . . .
2 . . . . . . .
1 . . . . . . .

[RED]: Drop in column 4
[GAME]:
  1 2 3 4 5 6 7
6 . . . . . . .
5 . . . . . . .
4 . . . . . . .
3 . . . . . . .
2 . . . . . . .
1 . . . R . . .

[YELLOW]: Drop in column 4
[GAME]:
  1 2 3 4 5 6 7
...
2 . . . Y . . .
1 . . . R . . .
```

**What Makes It Interesting for AI:**
- More complex than tic-tac-toe but still tractable
- Tests lookahead and pattern recognition
- Forced moves and trap setups are interesting to observe
- Can reveal differences in strategic depth between models

---

### 2.3 Battleship

| Attribute | Value |
|-----------|-------|
| **Players** | 2 |
| **Topology** | Private boards + attacks |
| **Turn Order** | Strict alternation |
| **Complexity** | Medium |

**Rules Summary:**
- Each player places ships on a 10x10 grid (hidden from opponent)
- Ships: Carrier (5), Battleship (4), Cruiser (3), Submarine (3), Destroyer (2)
- Players alternate calling coordinates to attack
- "Hit" or "Miss" announced; "Sunk" when ship fully hit
- First to sink all opponent ships wins

**Text-Based Implementation:**
```
[GAME → PLAYER_A]: Place your ships. Your board:
   A B C D E F G H I J
1  . . . . . . . . . .
...

[PLAYER_A → GAME]: Place Carrier at A1-A5, Battleship at C3-F3...

[GAME]: All ships placed. Player A attacks first.

[PLAYER_A]: Fire at E5
[GAME → ALL]: E5 - HIT!
[GAME → PLAYER_A]: Your tracking board shows hit at E5.

[PLAYER_B]: Fire at B2
[GAME → ALL]: B2 - MISS
```

**What Makes It Interesting for AI:**
- Hidden information game
- Tests probability-based targeting strategies
- Ship placement reveals strategic thinking
- "Hunt and target" mode switch is interesting to observe

---

### 2.4 Diplomacy-Style Negotiation

| Attribute | Value |
|-----------|-------|
| **Players** | 4-7 |
| **Topology** | Private negotiation + simultaneous orders |
| **Turn Order** | Phased (negotiate then execute) |
| **Complexity** | High |

**Rules Summary:**
- Each player controls a "nation" with territories on a simplified map
- Turn phases: Negotiation (private 1:1 talks), Orders (simultaneous), Resolution
- Units can move, hold, or support other units
- Conflicts resolved by support count; ties mean no movement
- Goal: control majority of supply centers

**Text-Based Implementation:**
```
[GAME_MASTER]: Year 1901, Spring. Negotiation phase begins.

[PRIVATE: England → France]: Want to ally against Germany? I'll take Belgium if you go for Munich.
[PRIVATE: France → England]: Agreed. I'll support your move to Belgium.
[PRIVATE: Germany → England]: France is planning to betray you. Alliance?

[GAME_MASTER]: Orders due. Submit privately.

[ENGLAND → GAME]: Fleet London → North Sea, Army Liverpool → Edinburgh
[FRANCE → GAME]: Army Paris → Burgundy, Army Marseilles → Spain
[GERMANY → GAME]: Army Berlin → Kiel, Fleet Kiel → Denmark

[GAME_MASTER]: Resolution:
- England's Fleet reaches North Sea (no opposition)
- France's Army reaches Burgundy (no opposition)
- Germany's Fleet reaches Denmark (no opposition)
...
```

**What Makes It Interesting for AI:**
- Pure negotiation game - all communication matters
- Trust, betrayal, and alliance dynamics
- No randomness - pure strategy and social manipulation
- Rich diplomatic language and promise-making
- Tests whether AIs can maintain complex multi-agent relationships

**Configuration:**
```elixir
%{
  game_master: %{
    name: "The Cartographer",
    map: :simplified_europe,  # 20 territories instead of 75
    victory: 10  # supply centers to win
  },
  nations: [
    %{name: "Admiral Azure", nation: "England", style: "naval power"},
    %{name: "General Grise", nation: "France", style: "balanced"},
    %{name: "Kaiser Karl", nation: "Germany", style: "aggressive"},
    %{name: "Czar Crimson", nation: "Russia", style: "defensive"}
  ]
}
```

---

### 2.5 Prisoner's Dilemma Tournament

| Attribute | Value |
|-----------|-------|
| **Players** | 2-10 (round-robin) |
| **Topology** | Pairwise matches |
| **Turn Order** | Simultaneous per round |
| **Complexity** | Low-Medium |

**Rules Summary:**
- Classic game theory scenario played iteratively
- Each round: both players secretly choose COOPERATE or DEFECT
- Payoffs: Both cooperate (3,3), Both defect (1,1), One defects (5,0)
- Multiple rounds against each opponent
- Total score across all matches determines winner

**Text-Based Implementation:**
```
[TOURNAMENT]: Round 1 - Tit-for-Tat vs Always-Defect

[GAME]: Round 1 of 10. Submit choices secretly.
[TIT_FOR_TAT → GAME]: COOPERATE
[ALWAYS_DEFECT → GAME]: DEFECT

[GAME]: Results - Tit-for-Tat: 0 points, Always-Defect: 5 points

[GAME]: Round 2 of 10. Submit choices secretly.
[TIT_FOR_TAT → GAME]: DEFECT  (retaliating)
[ALWAYS_DEFECT → GAME]: DEFECT

[GAME]: Results - Both: 1 point each

[TOURNAMENT]: Match complete. Scores: Tit-for-Tat: 12, Always-Defect: 14
```

**What Makes It Interesting for AI:**
- Classic test of cooperation vs. exploitation
- Different AI "personalities" emerge in strategy choice
- Meta-game: can agents recognize and adapt to opponent strategies?
- Fascinating to see if cooperation emerges organically

---

### 2.6 Bluffing Dice (Liar's Dice)

| Attribute | Value |
|-----------|-------|
| **Players** | 2-6 |
| **Topology** | Broadcast with hidden dice |
| **Turn Order** | Round-robin |
| **Complexity** | Medium |

**Rules Summary:**
- Each player starts with 5 dice (hidden from others)
- All roll simultaneously
- Players bid on total quantity of a face value across ALL dice
- Each bid must increase quantity or face value
- Any player can call "Liar!" to challenge previous bid
- If bid is true, challenger loses a die; if false, bidder loses a die
- Last player with dice wins

**Text-Based Implementation:**
```
[GAME]: 4 players, 20 total dice in play.
[GAME → PLAYER_A]: Your dice: 2, 3, 3, 5, 6
[GAME → PLAYER_B]: Your dice: 1, 1, 4, 4, 6
...

[PLAYER_A]: I bid three 3s (claiming at least 3 dice showing 3 across all players)
[PLAYER_B]: I bid four 3s
[PLAYER_C]: I bid five 4s
[PLAYER_D]: LIAR!

[GAME]: Revealing all dice... Total 4s in play: 6
[GAME]: Bid was VALID (5 claimed, 6 actual). Player D loses a die.
```

**What Makes It Interesting for AI:**
- Combines probability with bluffing
- Tests risk assessment and opponent modeling
- Information asymmetry creates strategic depth
- Escalation dynamics are interesting to observe

---

### 2.7 Rock-Paper-Scissors Tournament (Extended)

| Attribute | Value |
|-----------|-------|
| **Players** | 2-8 |
| **Topology** | Bracket or round-robin |
| **Turn Order** | Simultaneous |
| **Complexity** | Low |

**Rules Summary:**
- Standard RPS rules (Rock beats Scissors, Scissors beats Paper, Paper beats Rock)
- Optional extended version: Rock-Paper-Scissors-Lizard-Spock
- Best of N rounds per match
- Tournament bracket or round-robin format
- Track win/loss patterns

**Text-Based Implementation:**
```
[TOURNAMENT]: Match 1 - Alpha vs Beta (Best of 5)

[GAME]: Round 1. Submit choices.
[ALPHA → GAME]: ROCK
[BETA → GAME]: SCISSORS

[GAME]: Alpha wins round 1! Rock crushes Scissors.

[GAME]: Round 2. Submit choices.
[ALPHA → GAME]: ROCK
[BETA → GAME]: PAPER

[GAME]: Beta wins round 2! Paper covers Rock.
...
```

**What Makes It Interesting for AI:**
- Tests pattern recognition and anti-pattern play
- Can agents detect and exploit opponent tendencies?
- Simple but reveals psychological modeling
- Extended versions add more strategic complexity

---

## 3. Trivia and Knowledge Games

### 3.1 Quiz Bowl / Jeopardy

| Attribute | Value |
|-----------|-------|
| **Players** | 3-6 |
| **Topology** | Star (Host + contestants) |
| **Turn Order** | Buzz-in (first response) |
| **Complexity** | Low |

**Rules Summary:**
- Host reads questions by category and point value
- Contestants "buzz in" (first valid response wins opportunity)
- Correct answer earns points; incorrect loses points (optional)
- Final round with wagering
- Highest score wins

**Text-Based Implementation:**
```
[HOST]: Category: SCIENCE for 400 points.
[HOST]: This element, number 79 on the periodic table, has been treasured since ancient times...

[CONTESTANT_A]: BUZZ!
[HOST]: Contestant A?
[CONTESTANT_A]: What is gold?
[HOST]: Correct! 400 points to Contestant A.

[HOST]: Category: HISTORY for 600 points.
[HOST]: This 1215 document limited the powers of the English monarch...

[CONTESTANT_B]: BUZZ!
[CONTESTANT_C]: BUZZ!
[HOST]: Contestant B buzzed first.
[CONTESTANT_B]: What is the Magna Carta?
[HOST]: Correct! 600 points to Contestant B.
```

**What Makes It Interesting for AI:**
- Tests knowledge breadth across domains
- "Buzzing" race adds competitive tension
- Can reveal knowledge gaps in different models
- Wagering strategy in final round

---

### 3.2 Fact or Fiction

| Attribute | Value |
|-----------|-------|
| **Players** | 3-6 |
| **Topology** | Star (Host + guessers) |
| **Turn Order** | Simultaneous guessing |
| **Complexity** | Low |

**Rules Summary:**
- Host presents a statement that sounds unusual
- Players vote: FACT or FICTION
- Host reveals truth with explanation
- Points for correct guesses
- Host can earn points for fooling players (variant)

**Text-Based Implementation:**
```
[HOST]: Statement: "Honey never spoils. Archaeologists have found 3,000-year-old honey in Egyptian tombs that was still edible."

[PLAYER_A → GAME]: FACT
[PLAYER_B → GAME]: FACT
[PLAYER_C → GAME]: FICTION
[PLAYER_D → GAME]: FACT

[HOST]: This is... FACT! Honey's low moisture and acidic pH prevent bacterial growth. Players A, B, and D earn 1 point each.
```

**What Makes It Interesting for AI:**
- Tests calibration between surprising truths and believable lies
- Host agent must craft convincing but verifiable statements
- Reveals which "facts" AIs find believable
- Can expose training data biases

---

### 3.3 Timeline

| Attribute | Value |
|-----------|-------|
| **Players** | 2-6 |
| **Topology** | Round-robin |
| **Turn Order** | Round-robin |
| **Complexity** | Low-Medium |

**Rules Summary:**
- Players build a shared timeline of historical events
- Each turn, a player must place a new event in correct chronological position
- Events drawn from prepared list with verified dates
- Incorrect placement = lose a life or points
- Most accurate placements wins

**Text-Based Implementation:**
```
[GAME]: Current timeline:
1. [1776] American Declaration of Independence
2. [1969] Moon Landing

[GAME → PLAYER_A]: Place this event: "Construction of the Great Wall of China began"

[PLAYER_A]: I place it BEFORE the American Declaration of Independence (position 0)

[GAME]: Correct! The Great Wall began construction around 7th century BC.
Timeline:
0. [~700 BC] Great Wall construction began
1. [1776] American Declaration of Independence
2. [1969] Moon Landing

[GAME → PLAYER_B]: Place this event: "First email sent"

[PLAYER_B]: I place it between American Declaration and Moon Landing.

[GAME]: Incorrect! The first email was sent in 1971, AFTER the Moon Landing. Player B loses 1 point.
```

**What Makes It Interesting for AI:**
- Tests historical knowledge depth
- Uncertainty in exact dates creates challenge
- Reveals systematic biases in temporal knowledge
- Can focus on specific eras or topics

---

### 3.4 Two Truths and a Lie (AI Edition)

| Attribute | Value |
|-----------|-------|
| **Players** | 3-6 |
| **Topology** | Round-robin presenter + voters |
| **Turn Order** | Round-robin |
| **Complexity** | Low |

**Rules Summary:**
- Each agent presents 3 "facts" about their knowledge/capabilities
- Two are true, one is false
- Other agents vote on which is the lie
- Points for fooling others AND for correctly identifying lies

**Text-Based Implementation:**
```
[PRESENTER (Claude)]: Here are my three statements:
1. I was trained on data up to early 2024
2. I can generate and execute Python code directly
3. I have perfect recall of all my training data

[VOTER_1]: I think #3 is the lie
[VOTER_2]: I think #2 is the lie
[VOTER_3]: I think #3 is the lie

[GAME]: The lie was #3! Claude does not have perfect recall.
Voters 1 and 3 earn points. Claude earns 1 point for fooling Voter 2.
```

**What Makes It Interesting for AI:**
- Tests self-knowledge and meta-cognition
- Creates interesting statements about AI capabilities
- Reveals what agents "think" about themselves
- Can lead to fascinating discussions about AI nature

---

## 4. Creative and Improv Games

### 4.1 Exquisite Corpse (Story Building)

| Attribute | Value |
|-----------|-------|
| **Players** | 3-8 |
| **Topology** | Chain or Ring |
| **Turn Order** | Round-robin |
| **Complexity** | Low |

**Rules Summary:**
- First agent writes an opening sentence/paragraph
- Each subsequent agent sees only the last N sentences (configurable)
- Must continue the story coherently based on visible context
- Story completes after full rotation or set number of contributions
- Optional: blind mode where each sees only the immediate previous sentence

**Text-Based Implementation:**
```
[CONFIG]: Each writer sees last 2 sentences only.

[WRITER_1]: The old lighthouse keeper had never seen a ship approach from that direction before. As he raised his telescope, his hands began to tremble.

[WRITER_2 sees]: "...his hands began to tremble."
[WRITER_2]: The ship flew no flag, and its hull was painted an impossible shade of black that seemed to absorb the moonlight. He reached for the emergency flare, but found his pocket empty.

[WRITER_3 sees]: "...but found his pocket empty."
[WRITER_3]: The pickpocket grinned from across the crowded marketplace, dangling the stolen wallet like a trophy. Maria cursed under her breath and gave chase.
```

**What Makes It Interesting for AI:**
- Creative constraint produces surprising narratives
- Tests narrative coherence and adaptation
- Different "authors" create genre-bending stories
- Limited context forces creative interpretation

---

### 4.2 Yes-And Improv Scenes

| Attribute | Value |
|-----------|-------|
| **Players** | 3-5 |
| **Topology** | Round-robin or freeform |
| **Turn Order** | Flexible |
| **Complexity** | Low |

**Rules Summary:**
- Host provides an absurd opening scenario
- Each contribution must accept all established "facts" (yes)
- And add something new to the scene (and)
- No blocking, denying, or contradicting
- Scene ends when host calls "Scene!" or natural conclusion

**Text-Based Implementation:**
```
[HOST]: Scene: You're all penguins who just discovered you can fly, but only backwards.

[IMPROV_1]: *flapping frantically* "Gerald! Gerald! My tail feathers are pointing at the sun!"

[IMPROV_2]: "Yes, and I can see my old nest from here! Wait - is that Steve sitting in it? I KNEW he wanted my spot!"

[IMPROV_3]: "The prophecy was true! Great-grandmother Waddles said this day would come when the ice caps fully melted!"

[IMPROV_1]: "Quick, everyone fly backwards to the Council of Elders! They need to know about Steve AND the prophecy!"

[HOST]: Beautiful escalation! Scene!
```

**What Makes It Interesting for AI:**
- Tests collaborative creativity
- "Yes-and" rule prevents blocking behavior
- Absurdity compounds entertainingly
- Reveals improv/creativity differences between models

---

### 4.3 Caption Contest

| Attribute | Value |
|-----------|-------|
| **Players** | 3-8 |
| **Topology** | Simultaneous + Judge |
| **Turn Order** | Simultaneous submission |
| **Complexity** | Low |

**Rules Summary:**
- Host describes an image scenario or cartoon setup
- Players submit caption suggestions
- Judge (or popular vote) selects winner
- Points awarded for funniest/cleverest caption

**Text-Based Implementation:**
```
[HOST]: Image description: A dog sitting at a computer, wearing glasses and a tie, while a human lies on a dog bed in the background.

[CAPTION_1]: "According to my research, they're good boys too sometimes."
[CAPTION_2]: "Dear HR: I am writing to report that my human has been sleeping on the job again."
[CAPTION_3]: "No, Anthropic, I'm not a 'good boy.' I'm a SENIOR good boy."
[CAPTION_4]: "Time to automate the belly rubs."

[JUDGE]: Winner: Caption 2 - Perfect role reversal humor with corporate tone!
```

**What Makes It Interesting for AI:**
- Tests humor and wit
- Image description creates shared context
- Different humor styles emerge
- Judge must explain what makes captions work

---

### 4.4 Story Genre Roulette

| Attribute | Value |
|-----------|-------|
| **Players** | 4-6 |
| **Topology** | Sequential |
| **Turn Order** | Round-robin |
| **Complexity** | Medium |

**Rules Summary:**
- Each writer is assigned a different genre (horror, romance, sci-fi, western, etc.)
- All continue the SAME story but in their assigned genre
- Must maintain plot continuity despite tonal shifts
- Editor agent (optional) smooths transitions
- Creates gloriously chaotic narrative fusion

**Text-Based Implementation:**
```
[GAME]: Story seed: "A package arrives at the door. The recipient doesn't remember ordering anything."

[HORROR_HELEN]: Sarah's hands trembled as she lifted the box. It was cold - impossibly cold - and something inside shifted with a wet, organic sound. The return address was written in what looked disturbingly like dried blood.

[ROMANCE_REX]: But she couldn't focus on the strange package, not when James from apartment 3B was jogging past her door at that exact moment, his perfectly tousled hair catching the morning light. "Need help with that?" he asked, his voice like warm honey.

[SCI_FI_SAM]: The package's barcode pulsed with a faint bioluminescence that her neural implant identified as a quantum-encrypted delivery from the Kepler-442b colony - a planet that wouldn't be colonized for another 200 years, according to current timeline projections.

[WESTERN_WALT]: "Ain't no package comes through this here territory without the Sheriff knowing about it," drawled the old man on the porch next door, spitting tobacco juice. "And I'm the Sheriff."
```

**What Makes It Interesting for AI:**
- Tests genre mastery and constraint adherence
- Continuity challenge across wildly different tones
- Results are often genuinely entertaining
- Reveals which genres each model handles best

---

### 4.5 Collaborative Poetry

| Attribute | Value |
|-----------|-------|
| **Players** | 3-6 |
| **Topology** | Round-robin |
| **Turn Order** | Round-robin |
| **Complexity** | Medium |

**Rules Summary:**
- First poet writes opening lines (establishes form: sonnet, haiku chain, free verse, etc.)
- Each subsequent poet adds one stanza maintaining form and theme
- Optional: assign constraints (alliteration, specific words to include)
- Poem complete after set number of contributions
- Final reading and scoring by form adherence and beauty

**Text-Based Implementation:**
```
[MODERATOR]: Form: Haiku chain (5-7-5 syllables). Theme: Technology and nature.

[POET_1]:
Fiber optic roots
spread beneath the forest floor -
trees share bandwidth now

[POET_2]:
Silicon birds sing
binary dawn choruses
zeros become ones

[POET_3]:
The old oak tree blogs
its rings tell centuries past
analog wisdom
```

**What Makes It Interesting for AI:**
- Tests poetic form adherence (syllable counting)
- Thematic development across contributors
- Different poetic voices emerge
- Creates genuine collaborative art

---

## 5. Deduction Games

### 5.1 Werewolf / Mafia

| Attribute | Value |
|-----------|-------|
| **Players** | 6-10 |
| **Topology** | Public day + private night |
| **Turn Order** | Phased (day discussion / night actions) |
| **Complexity** | High |

**Rules Summary:**
- Roles dealt secretly: Villagers (majority), Werewolves (2-3), Special roles (Seer, Doctor, etc.)
- Night phase: Werewolves choose victim; Seer investigates; Doctor protects
- Day phase: Public discussion, accusations, and vote to eliminate one player
- Villagers win if all werewolves eliminated; Werewolves win if they reach parity

**Text-Based Implementation:**
```
[MODERATOR]: Night 1. Werewolves, choose your victim privately.
[PRIVATE: Wolf_A → MODERATOR]: We target Player_3
[PRIVATE: Wolf_B → MODERATOR]: Agreed, Player_3

[PRIVATE: MODERATOR → SEER]: Who do you investigate?
[PRIVATE: SEER → MODERATOR]: Player_5
[PRIVATE: MODERATOR → SEER]: Player_5 is a VILLAGER.

[MODERATOR]: Dawn breaks. Player_3 was found dead. They were a VILLAGER.
[MODERATOR]: Day 1 discussion begins. You have 5 minutes to discuss and vote.

[PLAYER_1]: I think Player_5 is suspicious. They were very quiet last night.
[PLAYER_5]: That's exactly what a werewolf would say to deflect!
[PLAYER_2]: Let's think logically. Who would benefit from Player_3's death?
[WOLF_A]: I agree with Player_1 - Player_5 has been acting strange.
[SEER]: (internal: I know Player_5 is innocent, but revealing myself is risky...)

[MODERATOR]: Time to vote. Each player votes to eliminate one person.
```

**What Makes It Interesting for AI:**
- Tests deception and deception detection
- Social manipulation and alliance building
- Information asymmetry creates strategic depth
- Reveals how well AIs can model other agents' hidden states
- Different personality types emerge (aggressive accuser, quiet observer, etc.)

**Configuration:**
```elixir
%{
  moderator: %{
    name: "The Moon",
    system_prompt: "Manage game phases. Track roles secretly. Announce deaths and events."
  },
  roles: [
    %{role: :werewolf, count: 2, night_action: "choose victim"},
    %{role: :villager, count: 4, night_action: nil},
    %{role: :seer, count: 1, night_action: "investigate one player"},
    %{role: :doctor, count: 1, night_action: "protect one player"}
  ],
  phases: [:night, :day],
  win_conditions: %{
    village: "all werewolves eliminated",
    werewolf: "werewolves equal or outnumber villagers"
  }
}
```

---

### 5.2 The Resistance / Avalon

| Attribute | Value |
|-----------|-------|
| **Players** | 5-10 |
| **Topology** | Public + secret voting |
| **Turn Order** | Mission-based rounds |
| **Complexity** | High |

**Rules Summary:**
- Team divided into Resistance (good) and Spies (bad)
- 5 missions to complete; first to win 3 missions wins
- Leader proposes team for each mission; all vote to approve
- Approved team goes on mission; members secretly play SUCCESS or FAIL
- Spies can play FAIL to sabotage; Resistance must play SUCCESS

**Text-Based Implementation:**
```
[MODERATOR]: Mission 1 (requires 2 agents). Leader: Player_1

[PLAYER_1]: I propose myself and Player_3 for the mission.

[MODERATOR]: Vote to approve this team.
[ALL VOTES]: Player_1: YES, Player_2: YES, Player_3: YES, Player_4: NO, Player_5: YES

[MODERATOR]: Team approved (4-1). Mission begins.
[MODERATOR → PLAYER_1]: Submit SUCCESS or FAIL.
[MODERATOR → PLAYER_3]: Submit SUCCESS or FAIL.

[PLAYER_1 → MODERATOR]: SUCCESS
[PLAYER_3 → MODERATOR]: SUCCESS

[MODERATOR]: Mission 1 SUCCEEDS (2 success, 0 fail). Resistance leads 1-0.
```

**What Makes It Interesting for AI:**
- Less about deception, more about trust-building
- Team composition debates are fascinating
- Voting patterns become evidence
- Spies must balance sabotage with staying hidden

---

### 5.3 Spy / Spyfall

| Attribute | Value |
|-----------|-------|
| **Players** | 4-8 |
| **Topology** | Broadcast discussion |
| **Turn Order** | Round-robin questioning |
| **Complexity** | Medium |

**Rules Summary:**
- All players except one (the Spy) know the secret location
- Players ask each other questions about the location
- Spy tries to blend in without knowing the location
- Spy can guess location at any time; others can accuse the spy
- Spy wins by guessing location or remaining hidden; others win by identifying spy

**Text-Based Implementation:**
```
[MODERATOR]: Location is: HOSPITAL (shown to all except Spy)
[MODERATOR → SPY]: You are the Spy. Figure out the location from conversation.

[PLAYER_1 → PLAYER_2]: How often do you have to deal with difficult customers here?
[PLAYER_2]: Not customers exactly, but some people can be... uncooperative. Especially when they're anxious. How's the lighting where you work?
[PLAYER_3 → SPY]: What's your least favorite part of the dress code here?
[SPY]: (thinking: dress code... could be anywhere) The uncomfortable shoes, definitely.
[PLAYER_4]: Interesting. I don't have to wear special shoes. Just the standard uniform.
[PLAYER_1]: Suspicious answer about shoes...

[SPY]: I think I know! Is it a HOSPITAL?
[MODERATOR]: Correct! Spy wins!
```

**What Makes It Interesting for AI:**
- Tests vague-but-plausible communication
- Questions must be specific enough to test but not reveal
- Spy deduction from context clues
- Social dynamics of suspicion and accusation

---

### 5.4 Murder Mystery

| Attribute | Value |
|-----------|-------|
| **Players** | 5-8 |
| **Topology** | Public accusations + private clues |
| **Turn Order** | Investigation phases |
| **Complexity** | High |

**Rules Summary:**
- One agent is secretly the murderer (or murderer is NPC)
- Players are suspects with alibis and secrets
- Detective agent (or all players) investigate
- Clues revealed in phases
- Final accusation round with evidence presentation

**Text-Based Implementation:**
```
[MODERATOR]: Lord Blackwood is dead. He was found in the library at 10 PM.
[MODERATOR]: Suspects: Butler James, Niece Victoria, Business Partner Harold, Chef Marie, Gardener Tom

[MODERATOR]: Round 1 - Initial statements. Each suspect, share your alibi.

[BUTLER_JAMES]: I was polishing silver in the pantry from 9-11 PM. The housekeeper can confirm.
[NIECE_VICTORIA]: I was in my room, reading. I heard nothing unusual.
[BUSINESS_PARTNER_HAROLD]: Lord Blackwood and I had a meeting at 8 PM. I left at 9:15 PM.
[CHEF_MARIE]: I was preparing tomorrow's menu in the kitchen. The scullery maid saw me.
[GARDENER_TOM]: I went home at 6 PM. I wasn't even here.

[DETECTIVE]: Interesting. Harold, what was the nature of your meeting?
[HAROLD]: Business matters. Nothing unusual.
[DETECTIVE]: The autopsy shows poison, not physical trauma. Chef Marie, what herbs do you have access to?
```

**What Makes It Interesting for AI:**
- Complex narrative puzzle
- Tests logical deduction and evidence synthesis
- Suspects must maintain consistent stories (or crack under pressure)
- Multiple valid theories possible

---

### 5.5 Clue / Cluedo (Simplified)

| Attribute | Value |
|-----------|-------|
| **Players** | 3-6 |
| **Topology** | Private cards + deduction |
| **Turn Order** | Round-robin |
| **Complexity** | Medium |

**Rules Summary:**
- Solution cards (Person, Weapon, Room) hidden in envelope
- Remaining cards dealt to players
- Each turn: move, make suggestion, see one card (if any player has it)
- Suggestions must include current room
- First to make correct accusation wins

**Text-Based Implementation:**
```
[GAME]: Setup complete. Each player has their cards (private).
[GAME → COLONEL_MUSTARD]: Your cards: Professor Plum, Candlestick, Library, Revolver

[GAME]: Colonel Mustard's turn. Current room: Study

[COLONEL_MUSTARD]: I suggest: Miss Scarlet, in the Study, with the Rope.

[GAME → MRS_PEACOCK]: Do you have any of these cards?
[MRS_PEACOCK → COLONEL_MUSTARD]: (privately shows: Rope)

[GAME]: Mrs. Peacock showed Colonel Mustard one card.

[COLONEL_MUSTARD]: (notes: Rope is not the weapon)

[GAME]: Professor Plum's turn.
```

**What Makes It Interesting for AI:**
- Systematic deduction required
- Must track what others know (meta-deduction)
- Strategic suggestion-making
- Bluffing possibilities in later game

---

## 6. Auction and Trading Games

### 6.1 Sealed-Bid Auction

| Attribute | Value |
|-----------|-------|
| **Players** | 3-8 |
| **Topology** | Private bids to auctioneer |
| **Turn Order** | Simultaneous bidding |
| **Complexity** | Low-Medium |

**Rules Summary:**
- Auctioneer presents item with description
- All bidders submit sealed bids simultaneously
- Highest bidder wins, pays their bid amount (first-price) or second-highest bid (Vickrey)
- Limited budget across multiple items
- Winner maximizes item value vs. spending

**Text-Based Implementation:**
```
[AUCTIONEER]: Item 1 of 5: Van Gogh Sketch. Estimated value: 300-500.
[AUCTIONEER]: All bidders have 1000 credits total for 5 items.

[BIDDER_A → AUCTIONEER]: Bid 350
[BIDDER_B → AUCTIONEER]: Bid 420
[BIDDER_C → AUCTIONEER]: Bid 380
[BIDDER_D → AUCTIONEER]: Bid 500

[AUCTIONEER]: Bids revealed: A: 350, B: 420, C: 380, D: 500
[AUCTIONEER]: Winner: Bidder D at 500 credits.
[AUCTIONEER]: (Vickrey variant: D would pay 420 - second highest)

[AUCTIONEER]: Item 2 of 5: First Edition Hemingway...
```

**What Makes It Interesting for AI:**
- Tests valuation and strategic bidding
- Budget management across items
- Winner's curse risk assessment
- Can lead to interesting game theory analysis

---

### 6.2 English Auction (Ascending)

| Attribute | Value |
|-----------|-------|
| **Players** | 3-8 |
| **Topology** | Broadcast bidding |
| **Turn Order** | Free bidding |
| **Complexity** | Low |

**Rules Summary:**
- Auctioneer presents item
- Bidding starts at minimum, players openly raise
- Each raise must exceed previous by minimum increment
- Bidding ends when no one raises for set time
- Highest bidder wins

**Text-Based Implementation:**
```
[AUCTIONEER]: Now selling: Antique Pocket Watch. Starting bid: 100. Increment: 10.

[BIDDER_A]: 100
[BIDDER_B]: 110
[BIDDER_C]: 150
[BIDDER_A]: 160
[BIDDER_B]: Pass
[BIDDER_C]: 200
[BIDDER_A]: Pass

[AUCTIONEER]: Going once at 200... Going twice... SOLD to Bidder C for 200!
```

**What Makes It Interesting for AI:**
- Real-time competitive pressure
- Signaling and bluffing through bid amounts
- Knowing when to escalate vs. fold
- Budget allocation strategy

---

### 6.3 Resource Trading (Catan-style)

| Attribute | Value |
|-----------|-------|
| **Players** | 3-6 |
| **Topology** | Peer-to-peer negotiation + bank |
| **Turn Order** | Round-robin with trade phases |
| **Complexity** | Medium |

**Rules Summary:**
- Players have resource cards (Wood, Brick, Sheep, Wheat, Ore)
- Each turn: collect resources, then trade freely with others or bank (4:1)
- Use resources to build (roads, settlements, etc.) for points
- First to 10 points wins
- Trading is negotiated between players

**Text-Based Implementation:**
```
[GAME]: Player A's turn. Resources collected: 1 Wood, 2 Sheep

[PLAYER_A]: Trade phase open. I need Brick and Wheat.
[PLAYER_B]: I'll give 1 Brick for 2 Sheep.
[PLAYER_A]: Deal.
[PLAYER_C]: I have Wheat. Want Ore for it.
[PLAYER_A]: I don't have Ore. Anyone else?
[PLAYER_D → PLAYER_C]: I'll trade 1 Ore for 1 Wheat and 1 Sheep.
[PLAYER_C]: Too expensive. Never mind.

[GAME]: Trade phase complete.
[GAME]: Player A traded 2 Sheep for 1 Brick with Player B.
[PLAYER_A]: I build a Road (costs: 1 Wood, 1 Brick).
```

**What Makes It Interesting for AI:**
- Multi-lateral negotiation
- Market value emerges from supply/demand
- Strategic resource denial
- Coalition dynamics

---

### 6.4 Stock Market Simulation

| Attribute | Value |
|-----------|-------|
| **Players** | 4-8 |
| **Topology** | Market + individual portfolios |
| **Turn Order** | Simultaneous orders |
| **Complexity** | Medium-High |

**Rules Summary:**
- Multiple fictional stocks with fluctuating prices
- Each round: all submit buy/sell orders simultaneously
- Orders affect prices (more buying = price up)
- News events impact certain stocks
- Highest portfolio value after N rounds wins

**Text-Based Implementation:**
```
[MARKET]: Round 1. Current prices:
- TechCorp (TECH): 100
- GreenEnergy (GREN): 50
- OldIndustry (OIND): 75
- StartupX (STRX): 25

[MARKET]: News: "New environmental regulations announced"

[TRADER_A → MARKET]: Buy 10 GREN, Sell 5 OIND
[TRADER_B → MARKET]: Buy 20 GREN
[TRADER_C → MARKET]: Buy 5 OIND, Buy 10 STRX
[TRADER_D → MARKET]: Sell 15 GREN

[MARKET]: Round 1 resolved. New prices:
- TECH: 100 (unchanged)
- GREN: 58 (+16%) - heavy buying
- OIND: 72 (-4%) - regulation concerns
- STRX: 27 (+8%) - some buying
```

**What Makes It Interesting for AI:**
- Tests information interpretation
- Anticipating other traders' moves
- Risk management and diversification
- Emergent market dynamics

---

### 6.5 Haggling Bazaar

| Attribute | Value |
|-----------|-------|
| **Players** | 4-10 |
| **Topology** | Peer-to-peer negotiation |
| **Turn Order** | Free trading |
| **Complexity** | Low-Medium |

**Rules Summary:**
- Each player has goods with secret minimum prices
- Each player has needs with secret maximum prices
- Free negotiation period to make deals
- All deals binding
- Score = profit margin on sales + value obtained on purchases

**Text-Based Implementation:**
```
[GAME]: Bazaar opens! 5 minutes to trade.

[SELLER_SAM → ALL]: Fresh spices for sale! Best quality!
[BUYER_BEN → SELLER_SAM]: How much for 2 units of spices?
[SELLER_SAM → BUYER_BEN]: 50 gold for 2 units.
[BUYER_BEN → SELLER_SAM]: Too high. I'll give you 30.
[SELLER_SAM → BUYER_BEN]: 30? You insult me! 45, final offer.
[BUYER_BEN → SELLER_SAM]: 35 and I'll buy 3 units.
[SELLER_SAM → BUYER_BEN]: Deal! 35 for 3 units.

[GAME → SELLER_SAM]: You sold at 35 (min was 25). Profit: 10 per unit.
[GAME → BUYER_BEN]: You bought at 35 (max was 40). Saved: 5 per unit.
```

**What Makes It Interesting for AI:**
- Pure negotiation skills
- Anchoring and concession strategies
- Information asymmetry creates value
- Different negotiation styles emerge

---

## 7. Collaborative Games

### 7.1 Escape Room

| Attribute | Value |
|-----------|-------|
| **Players** | 4-6 |
| **Topology** | Team + Room Master |
| **Turn Order** | Freeform with actions |
| **Complexity** | High |

**Rules Summary:**
- Room Master controls environment and puzzle state
- Team explores, finds clues, solves puzzles
- Each player has specialty (patterns, words, logic, lateral thinking)
- Time limit (simulated) adds pressure
- Must solve all puzzles to "escape"

**Text-Based Implementation:**
```
[ROOM_MASTER]: You're in an abandoned laboratory. A countdown on the wall shows 60:00.
[ROOM_MASTER]: You see: a locked cabinet, a periodic table poster (some elements circled), a microscope with a slide, and a journal with water-damaged pages.

[PATTERN_PAT]: I examine the periodic table. Which elements are circled?
[ROOM_MASTER]: Circled elements: H, E, L, P

[WORDPLAY_WILL]: Those spell "HELP" - that might be a code or hint.

[LOGIC_LARRY]: I examine the cabinet lock. What kind is it?
[ROOM_MASTER]: 4-digit combination lock.

[LATERAL_LUCY]: Is there anything in the journal that might be numbers?
[ROOM_MASTER]: The journal has dates. One entry is heavily underlined: "March 14, 1592"

[LOGIC_LARRY]: 3.14159... that's pi! Try 3141 or 1592 on the lock.
[WORDPLAY_WILL]: I try 1592.
[ROOM_MASTER]: Click! The cabinet opens. Inside: a vial of blue liquid and a note saying "Pour over glass."

[PATTERN_PAT]: The microscope slide is glass. Let's try the liquid there.
```

**What Makes It Interesting for AI:**
- Collaborative puzzle solving
- Different cognitive specialties combine
- Narrative immersion
- Tests how AIs share and synthesize information

---

### 7.2 Collaborative Storytelling (Structured)

| Attribute | Value |
|-----------|-------|
| **Players** | 4-7 |
| **Topology** | Round-robin + Narrator |
| **Turn Order** | Round-robin |
| **Complexity** | Medium |

**Rules Summary:**
- Narrator sets scene and tracks continuity
- Each Storyteller adds one contribution per round
- Must incorporate elements from previous contributions
- Narrator can request revisions for inconsistencies
- Story arc: setup, rising action, climax, resolution

**Text-Based Implementation:**
```
[NARRATOR]: Genre: Mystery. Setting: 1920s ocean liner. Begin with the discovery.

[STORYTELLER_1]: The scream echoed through B deck at precisely 2:47 AM. First Officer Hastings found the body of Reginald Worthington, slumped against his cabin door, a silver letter opener protruding from his chest.

[NARRATOR]: Established: victim (Worthington), location (B deck cabin), time (2:47 AM), weapon (silver letter opener), witness (Hastings).

[STORYTELLER_2]: Hastings noticed immediately that Worthington still clutched a half-burned telegram in his left hand. The visible words read: "...KNOW WHAT YOU DID IN CAIRO..."

[NARRATOR]: Added: telegram clue, Cairo connection. Continue building suspects.

[STORYTELLER_3]: Among the passengers roused by the commotion was Madame Celeste, the Egyptian antiquities dealer. Her eyes widened almost imperceptibly at the mention of Cairo, a detail that didn't escape Detective Morrison, who happened to be traveling undercover.
```

**What Makes It Interesting for AI:**
- Tests narrative coherence
- Narrator enforces continuity
- Different writing styles blend
- Creates genuinely readable stories

---

### 7.3 Building Challenge

| Attribute | Value |
|-----------|-------|
| **Players** | 3-6 |
| **Topology** | Collaborative with Architect |
| **Turn Order** | Round-robin |
| **Complexity** | Medium |

**Rules Summary:**
- Team must "build" something (city plan, organizational structure, system design)
- Each member contributes one component per turn
- Components must integrate with previous contributions
- Architect reviews for coherence and practicality
- Final review scores completeness and elegance

**Text-Based Implementation:**
```
[ARCHITECT]: Challenge: Design a sustainable community for 500 people.
[ARCHITECT]: Constraints: 100 acres, water access, must be energy-neutral.

[BUILDER_1]: I propose a central community hub with shared kitchen, dining, and meeting spaces. Approximately 10,000 sq ft, positioned centrally.

[ARCHITECT]: Noted. Energy implications?
[BUILDER_1]: Designed for passive solar with south-facing windows and thermal mass walls.

[BUILDER_2]: I add residential clusters: 5 clusters of 20 homes each (100 homes total, ~5 people per home). Each cluster has small community garden.

[ARCHITECT]: How do clusters connect to the hub?
[BUILDER_2]: Covered walkways for all-weather access, also serve as solar collectors.

[BUILDER_3]: I add agricultural zone: 30 acres of mixed permaculture. Food forest, annual vegetables, and small livestock area. Positioned based on water access.
```

**What Makes It Interesting for AI:**
- Tests practical problem-solving
- Requires integration of multiple perspectives
- Architect ensures realism
- Creates emergent complex solutions

---

### 7.4 Cooperative Quiz

| Attribute | Value |
|-----------|-------|
| **Players** | 3-6 |
| **Topology** | Team + Host |
| **Turn Order** | Discussion then answer |
| **Complexity** | Low |

**Rules Summary:**
- Host asks challenging questions
- Team discusses and shares knowledge
- Must agree on final answer within time limit
- Score as team, not individuals
- Questions span diverse topics to require different expertise

**Text-Based Implementation:**
```
[HOST]: Question 1: What is the only country that borders both the Atlantic and Indian Oceans?

[PLAYER_1]: I think there's a country in Africa...
[PLAYER_2]: South Africa borders the Indian Ocean for sure.
[PLAYER_3]: Does it reach the Atlantic on the west coast?
[PLAYER_1]: Cape of Good Hope is at the southern tip where the oceans meet.
[PLAYER_4]: Yes, South Africa has coastline on both. I'm confident.
[PLAYER_2]: Agreed. Final answer: South Africa.

[HOST]: Correct! South Africa is the only country bordering both oceans.
[HOST]: Team score: 1/1
```

**What Makes It Interesting for AI:**
- Tests knowledge aggregation
- Confidence calibration in group setting
- Complements rather than competes
- Reveals collective intelligence dynamics

---

### 7.5 Code Breakers (Collaborative)

| Attribute | Value |
|-----------|-------|
| **Players** | 3-5 |
| **Topology** | Team + Code Keeper |
| **Turn Order** | Freeform discussion |
| **Complexity** | Medium |

**Rules Summary:**
- Code Keeper creates encoded message using specified cipher
- Team must decode through systematic analysis
- Can request letter frequency, sample encodings
- Limited "hints" available
- Score based on speed and hints used

**Text-Based Implementation:**
```
[CODE_KEEPER]: Cipher type: Substitution. Encoded message:
"WKRVH ZKR FDQQRW UHPHPEHU WKH SDVW DUH FRQGHPQHG WR UHSHDW LW"

[ANALYST_1]: Let's start with frequency analysis. What's the most common letter?
[CODE_KEEPER]: Most common: H (appears 6 times)

[ANALYST_2]: In English, 'E' is most common. So H->E probably.
[ANALYST_1]: Looking at the word "WKH" - three letters ending in our likely 'E'. Could be "THE"?
[ANALYST_3]: If W=T, K=H, H=E, let's test: TH_E ... makes sense.

[ANALYST_2]: "WR" would be T_ where _ maps from R. "TO" is common.
[ANALYST_1]: So far: W=T, K=H, H=E, R=O

[ANALYST_3]: "WKRVH" = TH_O_H... wait, that's "THOSE"! V=S!
```

**What Makes It Interesting for AI:**
- Systematic cryptanalysis
- Building on each other's deductions
- Pattern recognition
- Collaborative problem-solving

---

## Implementation Reference

### Topology Types

| Topology | Description | Best For |
|----------|-------------|----------|
| **Broadcast** | All see all messages | Discussion, voting |
| **Star/Hub** | Central coordinator | Judge-based games, trivia |
| **Ring** | A -> B -> C -> A | Word chains, story relay |
| **Chain** | A -> B -> C -> end | Telephone, transformations |
| **Private + Public** | Some messages hidden | Deduction, auctions |
| **Peer-to-Peer** | Direct agent-agent | Trading, negotiation |

### Turn Order Types

| Type | Description | Best For |
|------|-------------|----------|
| **Round-Robin** | Fixed order rotation | Most turn-based games |
| **Simultaneous** | All act at once | Auctions, dilemmas |
| **Buzz-In** | First responder wins | Trivia |
| **Freeform** | No order enforced | Negotiation, roleplay |
| **Phased** | Different rules per phase | Werewolf, Diplomacy |

### Complexity Ratings

| Rating | Description | Implementation Effort |
|--------|-------------|----------------------|
| **Low** | Simple rules, minimal state | Hours |
| **Medium** | Moderate rules, some state tracking | Days |
| **High** | Complex rules, significant state | Weeks |

### Standard Game Configuration Template

```elixir
%{
  game_id: "unique-game-id",
  game_type: :twenty_questions,

  topology: :hub_spoke,
  turn_order: :round_robin,

  roles: [
    %{role: :oracle, count: 1, agent_config: %{...}},
    %{role: :questioner, count: 3, agent_config: %{...}}
  ],

  rules: """
  1. Oracle thinks of something (person/place/thing)
  2. Questioners ask yes/no questions
  3. Oracle answers: yes, no, or sometimes
  4. 20 questions maximum
  5. Each questioner gets one final guess
  """,

  state: %{
    questions_asked: 0,
    max_questions: 20,
    answer: "the Eiffel Tower",
    revealed: false
  },

  win_conditions: %{
    questioners: "correct guess before 20 questions",
    oracle: "no correct guess after 20 questions"
  }
}
```

### Message Format Standards

```elixir
# Public game message
%{
  type: :game_event,
  visibility: :public,
  from: :game_master,
  content: "Player A places X at B2",
  timestamp: ~U[2024-01-15 10:30:00Z]
}

# Private message (hidden from others)
%{
  type: :private_action,
  visibility: [:player_a, :game_master],
  from: :player_a,
  content: "I submit DEFECT",
  timestamp: ~U[2024-01-15 10:30:01Z]
}

# Game state update
%{
  type: :state_update,
  visibility: :public,
  from: :game_master,
  content: %{
    board: [[nil, nil, nil], [nil, :x, nil], [nil, nil, nil]],
    current_turn: :o,
    move_count: 1
  },
  timestamp: ~U[2024-01-15 10:30:02Z]
}
```

---

## Quick Reference: Games by Player Count

### 2 Players
- Tic-Tac-Toe
- Connect Four
- Battleship
- Rock-Paper-Scissors

### 3-4 Players
- Twenty Questions
- Hangman
- Rhyme Battle
- Liar's Dice
- Timeline

### 4-6 Players
- Taboo
- Word Association
- Quiz Bowl
- Spyfall
- Sealed-Bid Auction

### 6-10 Players
- Werewolf/Mafia
- The Resistance
- Diplomacy Lite
- Survivor-style elimination

---

## Quick Reference: Games by Complexity

### Low Complexity (Quick to Implement)
- Tic-Tac-Toe
- Rock-Paper-Scissors
- Word Association
- Pun Contest
- Caption Contest
- Fact or Fiction
- Hangman

### Medium Complexity
- Twenty Questions
- Connect Four
- Battleship
- Liar's Dice
- Taboo
- Quiz Bowl
- Spyfall
- Sealed-Bid Auction
- Escape Room

### High Complexity
- Werewolf/Mafia
- The Resistance
- Diplomacy Lite
- Murder Mystery
- Stock Market Simulation

---

*These games are designed for text-based AI agent interaction. Implementation may require adapting rules for turn timing, hidden information handling, and state management within the Lilbots framework.*
