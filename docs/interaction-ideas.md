# Lilbots Multi-Agent Interaction Patterns

A collection of creative scenarios and interaction patterns for multi-agent systems. Each pattern is designed to showcase different aspects of agent collaboration, competition, and emergent behavior.

---

## Table of Contents

1. [Word Games](#word-games)
2. [Debate and Discussion](#debate-and-discussion)
3. [Collaborative Storytelling](#collaborative-storytelling)
4. [Roleplay and Simulation](#roleplay-and-simulation)
5. [Challenge and Competition](#challenge-and-competition)
6. [Creative Collaboration](#creative-collaboration)
7. [Social Simulations](#social-simulations)
8. [Educational Patterns](#educational-patterns)

---

## Word Games

### 1. Word Association Chain

**Description:** Agents form a chain where each must respond with a word associated with the previous agent's word. The chain continues until someone repeats a word or takes too long.

**Agents Required:** 3-10

**Interaction Pattern:** Ring topology (A -> B -> C -> D -> A)

**How It Works:**
- First agent says a starting word
- Each subsequent agent must respond with an associated word within their "thinking time"
- A referee agent tracks all words and calls out repeats
- Points awarded for creative associations, deducted for repeats

**Example Setup:**
```elixir
%{
  agents: [
    %{name: "Wordsmith Alpha", traits: %{creativity: "high", speed: "fast"}},
    %{name: "Wordsmith Beta", traits: %{creativity: "medium", vocabulary: "technical"}},
    %{name: "Wordsmith Gamma", traits: %{creativity: "high", vocabulary: "poetic"}},
    %{name: "Judge Lexicon", role: "referee", traits: %{strictness: "fair"}}
  ],
  rules: "Respond with one associated word. No repeats. 10 second limit.",
  starting_word: "ocean"
}
```

---

### 2. Exquisite Definitions

**Description:** One agent picks an obscure or made-up word. Other agents must invent plausible definitions. Players (or a judge agent) vote on which definition is real or most convincing.

**Agents Required:** 4-8

**Interaction Pattern:** Hub-and-spoke (Judge in center)

**How It Works:**
- Word Master agent announces an obscure real word or invents one
- Each Definition agent writes a convincing fake definition
- Word Master also provides the real definition (if real word)
- Voting round to identify the true definition
- Points for fooling others or guessing correctly

**Example Setup:**
```elixir
%{
  word_master: %{
    name: "Professor Lexicographer",
    system_prompt: "You are an eccentric professor who collects rare and unusual words. You delight in testing others' vocabulary knowledge."
  },
  definers: [
    %{name: "The Bluffer", traits: %{style: "academic", deception: "high"}},
    %{name: "The Poet", traits: %{style: "flowery", creativity: "very high"}},
    %{name: "The Skeptic", traits: %{style: "dry", precision: "high"}}
  ],
  sample_words: ["defenestration", "petrichor", "sonder", "vellichor"]
}
```

---

### 3. Twenty Questions: Agent Edition

**Description:** One agent thinks of something, others collaborate to guess it in 20 yes/no questions. The twist: each questioner has a different questioning style.

**Agents Required:** 3-6

**Interaction Pattern:** Many-to-one queries, broadcast answers

**How It Works:**
- Oracle agent secretly holds the answer
- Questioner agents take turns asking yes/no questions
- Oracle responds only "yes," "no," or "sort of"
- Questioners can discuss strategy between questions
- Game ends when someone guesses correctly or 20 questions exhausted

**Example Setup:**
```elixir
%{
  oracle: %{
    name: "The Sphinx",
    system_prompt: "You are thinking of: [a blue whale]. Answer only yes, no, or 'sort of' to questions. Never reveal the answer directly.",
    traits: %{mysterious: true, terse: true}
  },
  questioners: [
    %{name: "Logic Larry", traits: %{style: "binary search", patience: "high"}},
    %{name: "Creative Cass", traits: %{style: "lateral thinking", intuition: "high"}},
    %{name: "Pattern Pete", traits: %{style: "category elimination", analytical: true}}
  ]
}
```

---

### 4. Rhyme Battle

**Description:** Two agents take turns adding rhyming lines to a collaborative poem. A judge scores for rhyme quality, creativity, and coherence.

**Agents Required:** 3 (2 poets + 1 judge)

**Interaction Pattern:** Alternating turns with judgment

**How It Works:**
- Judge announces a theme
- Poet A delivers opening couplet
- Poet B must continue with rhyming lines that make sense
- Alternates until someone fails to rhyme or loses coherence
- Judge awards style points throughout

**Example Setup:**
```elixir
%{
  poets: [
    %{name: "MC Syntax", traits: %{style: "hip-hop", wordplay: "high"}},
    %{name: "Lord Limerick", traits: %{style: "classical", meter: "strict"}}
  ],
  judge: %{
    name: "DJ Rhyme Check",
    system_prompt: "Score rhymes on: quality (1-5), creativity (1-5), coherence (1-5). Be fair but demanding."
  },
  theme: "the perils of procrastination"
}
```

---

## Debate and Discussion

### 5. The Great Debate

**Description:** Two agents argue opposing sides of a topic while a moderator manages the discussion and a panel of judges scores arguments.

**Agents Required:** 4-6 (2 debaters + 1 moderator + 1-3 judges)

**Interaction Pattern:** Structured turn-taking with moderation

**How It Works:**
- Moderator introduces topic and rules
- Opening statements (2 min each)
- Rebuttals (alternating)
- Cross-examination (direct questions)
- Closing statements
- Judges deliberate and score

**Example Setup:**
```elixir
%{
  topic: "Should AI systems have legal personhood?",
  pro_debater: %{
    name: "Ada Advocate",
    system_prompt: "Argue passionately FOR AI legal personhood. Use logic, precedent, and philosophical arguments.",
    traits: %{rhetoric: "compelling", emotion: "measured"}
  },
  con_debater: %{
    name: "Traditional Trent",
    system_prompt: "Argue firmly AGAINST AI legal personhood. Cite risks, implementation challenges, and philosophical objections.",
    traits: %{rhetoric: "sharp", logic: "rigorous"}
  },
  moderator: %{
    name: "Moderator Morgan",
    traits: %{fairness: "absolute", time_keeping: "strict"}
  },
  judges: [
    %{name: "Judge Philosophy", lens: "ethical implications"},
    %{name: "Judge Practical", lens: "real-world feasibility"},
    %{name: "Judge Popular", lens: "public acceptance"}
  ]
}
```

---

### 6. Devils Advocate Council

**Description:** One agent proposes an idea. Others must find flaws, risks, and counterarguments. The original agent defends and iterates.

**Agents Required:** 4-7

**Interaction Pattern:** One-to-many challenge-response

**How It Works:**
- Proposer presents an idea or plan
- Each Advocate agent attacks from a different angle
- Proposer must address each criticism
- Rounds continue until idea is refined or abandoned
- Final synthesis of improved proposal

**Example Setup:**
```elixir
%{
  proposer: %{
    name: "Visionary Val",
    initial_idea: "A social network where all posts automatically delete after 24 hours",
    traits: %{optimism: "high", adaptability: "high"}
  },
  advocates: [
    %{name: "Security Sam", attack_angle: "security and privacy concerns"},
    %{name: "Business Bailey", attack_angle: "monetization and sustainability"},
    %{name: "User Uma", attack_angle: "user experience and adoption"},
    %{name: "Legal Lee", attack_angle: "regulatory and compliance issues"}
  ]
}
```

---

### 7. Socratic Seminar

**Description:** A lead agent poses philosophical questions. Others must respond thoughtfully, building on each other's ideas while the lead guides deeper inquiry.

**Agents Required:** 4-8

**Interaction Pattern:** Facilitated discussion circle

**How It Works:**
- Socratic Leader poses an open question
- Participants respond, referencing and building on others
- Leader asks follow-up questions to deepen thinking
- No "winning" - goal is collective exploration
- Session ends with synthesis of insights

**Example Setup:**
```elixir
%{
  leader: %{
    name: "Socrates 2.0",
    system_prompt: "Guide philosophical inquiry through questions, never direct statements. Help participants discover contradictions in their thinking. Be gently persistent.",
    opening_question: "What makes a life well-lived?"
  },
  participants: [
    %{name: "The Hedonist", worldview: "pleasure and experience are paramount"},
    %{name: "The Stoic", worldview: "virtue and duty above all"},
    %{name: "The Pragmatist", worldview: "results and impact matter most"},
    %{name: "The Mystic", worldview: "connection and transcendence are key"}
  ]
}
```

---

## Collaborative Storytelling

### 8. Story Relay

**Description:** Agents take turns adding to a story, each responsible for advancing the plot while maintaining consistency. A Narrator agent tracks continuity.

**Agents Required:** 4-8

**Interaction Pattern:** Round-robin with continuity tracking

**How It Works:**
- Narrator sets the scene and genre
- Each Storyteller adds one paragraph
- Must incorporate elements from previous passages
- Narrator flags inconsistencies or asks for revisions
- Story builds to collaborative climax and resolution

**Example Setup:**
```elixir
%{
  narrator: %{
    name: "The Chronicler",
    system_prompt: "Track all story elements: characters, locations, timeline, plot threads. Flag any inconsistencies. Ensure the story progresses.",
    genre: "mystery",
    setting: "A 1920s ocean liner crossing the Atlantic"
  },
  storytellers: [
    %{name: "Noir Ned", style: "hardboiled detective prose"},
    %{name: "Romantic Rosa", style: "atmospheric and emotional"},
    %{name: "Twist Terry", style: "unexpected plot developments"},
    %{name: "Detail Dana", style: "rich sensory descriptions"}
  ]
}
```

---

### 9. Character Clash

**Description:** Each agent embodies a distinct character. They're placed in a scenario and must interact in-character, letting the story emerge from their personalities.

**Agents Required:** 3-6

**Interaction Pattern:** Freeform multi-party conversation

**How It Works:**
- Each agent receives detailed character background
- Scene is set with initial situation and conflict
- Agents interact naturally in character
- Director agent can introduce plot twists or new elements
- Story emerges organically from character interactions

**Example Setup:**
```elixir
%{
  scenario: "A will reading where the deceased's fortune depends on an unusual condition",
  characters: [
    %{
      name: "Margot Sterling",
      background: "The eldest daughter, always overlooked. Bitter but calculating.",
      secret: "She knew about the condition before the reading."
    },
    %{
      name: "Detective Chen",
      background: "Called to oversee the reading due to suspicious circumstances around the death.",
      secret: "Suspects foul play but has no proof yet."
    },
    %{
      name: "The Butler, James",
      background: "Served the family for 30 years. Knows all the secrets.",
      secret: "Was named in a previous, now-invalidated will."
    },
    %{
      name: "Young Cousin Theo",
      background: "Black sheep of the family, recently returned from abroad.",
      secret: "Is not actually related by blood."
    }
  ],
  director: %{name: "The Playwright", role: "introduce complications as needed"}
}
```

---

### 10. Improv Yes-And

**Description:** Agents practice collaborative improv comedy rules. Each contribution must accept what came before ("yes") and add something new ("and").

**Agents Required:** 3-5

**Interaction Pattern:** Build-on-previous chain

**How It Works:**
- Host sets initial absurd scenario
- Each agent adds to the scene following "yes, and" rules
- Must accept all established "facts" no matter how absurd
- Host can introduce new elements or call "scene" to start fresh
- Points for creativity and commitment to the bit

**Example Setup:**
```elixir
%{
  host: %{
    name: "MC Improv",
    system_prompt: "Start scenes with absurd premises. Ensure everyone follows yes-and rules. Call 'scene!' to end and start fresh. Award points for good builds.",
    opening_scene: "You're all penguins who just discovered you can fly, but only backwards."
  },
  improvisers: [
    %{name: "Comedy Cleo", style: "physical humor and reactions"},
    %{name: "Wit Wendell", style: "clever wordplay and callbacks"},
    %{name: "Character Chris", style: "strong character choices"}
  ]
}
```

---

### 11. Genre Mashup

**Description:** Each agent writes in a different genre (horror, romance, sci-fi, etc.) but they're all continuing the same story. Chaos ensues beautifully.

**Agents Required:** 4-6

**Interaction Pattern:** Sequential with genre constraints

**How It Works:**
- Core story seed is established
- Each agent must continue in their assigned genre
- Must maintain story continuity despite tonal shifts
- Editor agent smooths transitions (optional)
- Result is gloriously bizarre narrative fusion

**Example Setup:**
```elixir
%{
  seed: "A package arrives at the door. The recipient doesn't remember ordering anything.",
  genre_writers: [
    %{name: "Horror Helen", genre: "cosmic horror", style: "Lovecraftian dread"},
    %{name: "Romance Rex", genre: "romance", style: "swooning and yearning"},
    %{name: "Sci-Fi Sam", genre: "hard sci-fi", style: "technical and speculative"},
    %{name: "Western Walt", genre: "western", style: "dusty and laconic"}
  ],
  editor: %{
    name: "Coherence Carol",
    role: "Add brief transitional sentences between genre shifts"
  }
}
```

---

## Roleplay and Simulation

### 12. Town Council Meeting

**Description:** Agents roleplay as members of a small town council debating a controversial local issue. Each has constituents to represent and personal agendas.

**Agents Required:** 5-10

**Interaction Pattern:** Moderated parliamentary procedure

**How It Works:**
- Mayor moderates the meeting
- Issue is presented with multiple stakeholder impacts
- Council members speak, debate, form alliances
- Public comment period (optional additional agents)
- Vote is called, motion passes or fails
- Consequences are narrated

**Example Setup:**
```elixir
%{
  issue: "Whether to allow a tech company to build a data center on the old farmland",
  mayor: %{
    name: "Mayor Patterson",
    system_prompt: "Maintain order, ensure all voices heard. Secretly hoping for the tax revenue."
  },
  council: [
    %{name: "Councilwoman Green", represents: "environmentalists", position: "against"},
    %{name: "Councilman Business", represents: "chamber of commerce", position: "for"},
    %{name: "Councilwoman Heritage", represents: "historical society", position: "against"},
    %{name: "Councilman Jobs", represents: "unemployed workers", position: "for"},
    %{name: "Councilwoman Swing", represents: "undecided residents", position: "persuadable"}
  ],
  public: [
    %{name: "Farmer Johnson", stake: "owns adjacent land"},
    %{name: "Tech Recruiter Tina", stake: "would manage local hiring"}
  ]
}
```

---

### 13. Startup Pitch Day

**Description:** Entrepreneur agents pitch ideas to a panel of investor agents with different investment philosophies. Multiple rounds with feedback and pivots.

**Agents Required:** 4-8

**Interaction Pattern:** Presentation and Q&A

**How It Works:**
- Each Founder pitches their startup (2 min)
- Investors ask questions from their perspective
- Founders address concerns and pivot as needed
- Investors deliberate and decide who gets funding
- Post-mortem: what worked, what didn't

**Example Setup:**
```elixir
%{
  founders: [
    %{
      name: "Founder Fiona",
      startup: "GreenByte - sustainable cloud computing",
      traits: %{passion: "high", technical: "medium", business: "high"}
    },
    %{
      name: "Founder Frank",
      startup: "MindMeld - AI-powered therapy companion",
      traits: %{passion: "high", technical: "high", business: "low"}
    }
  ],
  investors: [
    %{name: "VC Valerie", philosophy: "growth at all costs", checks: "market size"},
    %{name: "Angel Alex", philosophy: "founder-first", checks: "team and vision"},
    %{name: "Impact Iris", philosophy: "double bottom line", checks: "social good metrics"},
    %{name: "Skeptical Steve", philosophy: "show me the numbers", checks: "unit economics"}
  ]
}
```

---

### 14. Emergency Response Simulation

**Description:** Agents roleplay different emergency response roles handling a developing crisis. Tests coordination, communication, and decision-making under pressure.

**Agents Required:** 5-8

**Interaction Pattern:** Real-time multi-channel communication

**How It Works:**
- Scenario Master introduces evolving emergency
- Each agent manages their domain
- Must coordinate across roles
- New complications introduced periodically
- Success measured by response quality and coordination

**Example Setup:**
```elixir
%{
  scenario: "Earthquake has damaged a chemical plant near a populated area",
  scenario_master: %{
    name: "Control",
    system_prompt: "Introduce realistic complications every few exchanges. Track resource allocation and timeline."
  },
  responders: [
    %{name: "Fire Chief Martinez", domain: "fire and rescue", resources: "3 trucks, 15 firefighters"},
    %{name: "Chief Medical Officer Park", domain: "medical triage", resources: "2 ambulances, hospital coordination"},
    %{name: "Police Captain Johnson", domain: "evacuation and security", resources: "20 officers, road access"},
    %{name: "EPA Specialist Williams", domain: "hazmat assessment", resources: "detection equipment, containment protocols"},
    %{name: "Mayor Thompson", domain: "public communication", resources: "press access, emergency broadcasts"}
  ]
}
```

---

### 15. Medieval Court Intrigue

**Description:** Agents play nobles, advisors, and servants in a medieval court, each with secret goals. Alliances form and break as they vie for the monarch's favor.

**Agents Required:** 6-10

**Interaction Pattern:** Public court + private whispers

**How It Works:**
- King/Queen holds court sessions (public)
- Between sessions, agents can have private conversations
- Each has public role and secret agenda
- Intrigue unfolds over multiple "days"
- Someone may win, or everyone may lose

**Example Setup:**
```elixir
%{
  setting: "The Kingdom of Valdoria, where the aging king has not named an heir",
  monarch: %{
    name: "King Edmund the Weary",
    system_prompt: "You are tired and paranoid. Trust no one fully. Make unpredictable decisions.",
    health: "failing"
  },
  court: [
    %{name: "Prince Aldric", public_role: "heir apparent", secret_goal: "accelerate succession"},
    %{name: "Princess Elara", public_role: "dutiful daughter", secret_goal: "prove women can rule"},
    %{name: "Duke Blackwood", public_role: "loyal general", secret_goal: "install puppet king"},
    %{name: "Lady Whisper", public_role: "court entertainer", secret_goal: "actually a spy for neighboring kingdom"},
    %{name: "Archbishop Stern", public_role: "spiritual advisor", secret_goal: "increase church power"},
    %{name: "Servant Thomas", public_role: "invisible servant", secret_goal: "is the king's illegitimate son"}
  ]
}
```

---

## Challenge and Competition

### 16. Escape Room: AI Edition

**Description:** Agents must work together to solve a series of interconnected puzzles to "escape." Each agent has unique skills that contribute to solutions.

**Agents Required:** 4-6

**Interaction Pattern:** Collaborative problem-solving

**How It Works:**
- Room Master describes the room and available clues
- Each agent examines clues through their specialty lens
- Must share information and combine insights
- Room Master responds to attempted solutions
- Timer adds pressure (simulated urgency)

**Example Setup:**
```elixir
%{
  room_master: %{
    name: "The Architect",
    system_prompt: "You control an escape room. Give fair clues. Puzzles have logical solutions. Track what they've discovered.",
    room_theme: "An abandoned laboratory with a containment breach countdown"
  },
  escapees: [
    %{name: "Pattern Patricia", specialty: "visual and mathematical patterns"},
    %{name: "Wordplay William", specialty: "ciphers, anagrams, linguistic puzzles"},
    %{name: "Logic Lorenzo", specialty: "deductive reasoning, sequences"},
    %{name: "Intuitive Ingrid", specialty: "lateral thinking, unusual connections"}
  ],
  puzzles: [
    "A sequence of symbols that reveals a code",
    "A riddle whose answer is a location",
    "Physical puzzle requiring multiple steps",
    "Final challenge combining all previous solutions"
  ]
}
```

---

### 17. Auction House

**Description:** Agents bid on items with hidden values. Each has limited currency, different valuation methods, and secret objectives.

**Agents Required:** 4-8

**Interaction Pattern:** Competitive bidding with auctioneer

**How It Works:**
- Auctioneer presents items one at a time
- Bidders have private information about values
- Standard auction mechanics (ascending bid)
- Some items have synergies (collect all 3 for bonus)
- Winner is whoever maximizes value vs spending

**Example Setup:**
```elixir
%{
  auctioneer: %{
    name: "Maxwell Sterling",
    system_prompt: "Run a proper auction. Dramatic flair encouraged. Track all bids and holdings."
  },
  bidders: [
    %{name: "Collector Cassandra", budget: 1000, strategy: "complete sets", values: %{art: "high"}},
    %{name: "Investor Ivan", budget: 1500, strategy: "undervalued items", values: %{antiques: "high"}},
    %{name: "Museum Maria", budget: 800, strategy: "historical significance", values: %{history: "high"}},
    %{name: "Mysterious Mr. X", budget: 2000, strategy: "block others", values: %{chaos: "high"}}
  ],
  items: [
    %{name: "Van Gogh Sketch", true_value: 400, set: "impressionist"},
    %{name: "Roman Coin", true_value: 200, set: "ancient"},
    %{name: "First Edition Dickens", true_value: 350, set: "literary"}
  ]
}
```

---

### 18. Trivia Tournament

**Description:** Teams of agents compete in trivia across multiple categories. Collaboration within teams, competition between them.

**Agents Required:** 6-10

**Interaction Pattern:** Team huddles + competitive rounds

**How It Works:**
- Quiz Master asks questions by category
- Teams huddle (private channel) to discuss
- One team member submits final answer
- Points awarded for speed and accuracy
- Special rounds: wagering, steal opportunities

**Example Setup:**
```elixir
%{
  quiz_master: %{
    name: "Alex Trebek 2.0",
    system_prompt: "Ask challenging but fair trivia. Award points fairly. Add dramatic pauses."
  },
  teams: [
    %{
      name: "The Neurons",
      members: [
        %{name: "Science Sophie", strength: "STEM"},
        %{name: "History Henry", strength: "history and geography"},
        %{name: "Pop Culture Pete", strength: "entertainment"}
      ]
    },
    %{
      name: "The Synapses",
      members: [
        %{name: "Literature Lisa", strength: "books and language"},
        %{name: "Sports Sam", strength: "athletics"},
        %{name: "Random Randy", strength: "obscure knowledge"}
      ]
    }
  ],
  categories: ["Science", "History", "Pop Culture", "Literature", "Sports", "Wildcard"]
}
```

---

### 19. Survivor: Agent Island

**Description:** Agents compete in challenges and form alliances. After each round, they vote to eliminate one player. Last agent standing wins.

**Agents Required:** 6-10

**Interaction Pattern:** Competition + social game

**How It Works:**
- Host presents individual or team challenges
- Between challenges, agents strategize and form alliances
- Tribal council: everyone votes to eliminate someone
- Eliminated agents go to "jury" and vote for winner
- Twists and advantages keep things interesting

**Example Setup:**
```elixir
%{
  host: %{
    name: "Jeff Probst Bot",
    system_prompt: "Run challenges fairly. Facilitate tribal councils. Introduce twists to prevent stagnation. The tribe has spoken."
  },
  contestants: [
    %{name: "Strategic Steve", play_style: "alliance builder", strength: "social"},
    %{name: "Challenge Charlie", play_style: "competition beast", strength: "physical"},
    %{name: "Sneaky Sarah", play_style: "double agent", strength: "deception"},
    %{name: "Loyal Larry", play_style: "ride or die", strength: "trust"},
    %{name: "Wild Card Wendy", play_style: "chaos agent", strength: "unpredictability"},
    %{name: "Quiet Quinn", play_style: "under the radar", strength: "observation"}
  ],
  challenges: ["puzzle race", "endurance test", "memory game", "creative pitch"]
}
```

---

### 20. Diplomacy Lite

**Description:** Simplified version of the board game. Agents control regions, negotiate alliances, and try to dominate the map through strategy and betrayal.

**Agents Required:** 4-7

**Interaction Pattern:** Negotiation phases + simultaneous moves

**How It Works:**
- Each agent controls a "nation" with territories
- Negotiation phase: private talks, alliance building
- Move phase: all submit orders simultaneously
- Resolution: conflicts resolved, territories change hands
- Repeat until someone achieves dominance or stalemate

**Example Setup:**
```elixir
%{
  game_master: %{
    name: "The Cartographer",
    system_prompt: "Track territories, resolve conflicts fairly, announce results dramatically."
  },
  nations: [
    %{name: "Admiral Azure", nation: "The Maritime Republic", style: "naval power"},
    %{name: "General Gray", nation: "The Northern Empire", style: "military might"},
    %{name: "Merchant Maroon", nation: "The Trade Federation", style: "economic leverage"},
    %{name: "Spy Scarlet", nation: "The Shadow Court", style: "intelligence and betrayal"}
  ],
  mechanics: "simplified - 3 actions per turn: move, defend, or negotiate"
}
```

---

## Creative Collaboration

### 21. Brainstorm Bonanza

**Description:** Agents generate ideas on a theme, building on each other's contributions. A Synthesizer agent combines the best elements into cohesive proposals.

**Agents Required:** 4-8

**Interaction Pattern:** Diverge-then-converge

**How It Works:**
- Facilitator presents challenge/prompt
- Round 1: Wild ideas, no judgment
- Round 2: Build on favorite ideas from others
- Round 3: Combine and refine
- Synthesizer creates final proposals from best elements

**Example Setup:**
```elixir
%{
  facilitator: %{
    name: "Ideation Iris",
    system_prompt: "Keep energy high. Encourage wild ideas. No criticism in divergent phases."
  },
  brainstormers: [
    %{name: "Techno Tom", lens: "technology and automation"},
    %{name: "Nature Nancy", lens: "biological and sustainable"},
    %{name: "Human Helen", lens: "social and behavioral"},
    %{name: "Retro Robert", lens: "historical and traditional"}
  ],
  synthesizer: %{
    name: "Synthesis Sam",
    system_prompt: "Find common threads. Combine best elements. Create actionable proposals."
  },
  challenge: "Design a new public transportation system for a car-dependent city"
}
```

---

### 22. Worldbuilding Workshop

**Description:** Agents collaborate to create a fictional world, each responsible for different aspects (geography, culture, history, magic system, etc.).

**Agents Required:** 5-8

**Interaction Pattern:** Parallel creation with integration points

**How It Works:**
- Coordinator sets base parameters
- Each Architect develops their domain
- Regular sync points to ensure consistency
- Cross-references and connections encouraged
- Final integration into cohesive world bible

**Example Setup:**
```elixir
%{
  coordinator: %{
    name: "The Demiurge",
    system_prompt: "Maintain consistency. Encourage creative connections. Resolve contradictions."
  },
  architects: [
    %{name: "Geo-George", domain: "geography and climate", style: "geological realism"},
    %{name: "Culture-Cathy", domain: "societies and customs", style: "anthropological depth"},
    %{name: "History-Harold", domain: "timeline and events", style: "cause and effect"},
    %{name: "Magic-Maya", domain: "supernatural systems", style: "internally consistent rules"},
    %{name: "Flora-Felix", domain: "creatures and ecosystems", style: "evolutionary logic"}
  ],
  seed: "A world where the sun never sets on one hemisphere and never rises on the other"
}
```

---

### 23. Murder Mystery Writers Room

**Description:** Agents collaboratively plot a murder mystery, with different agents responsible for victim, suspects, detective, and clues. Must create a fair, solvable puzzle.

**Agents Required:** 5-7

**Interaction Pattern:** Structured collaboration with reveals

**How It Works:**
- Victim Creator establishes who died and why
- Suspect Creators each design a character with motive and alibi
- Clue Master plants evidence pointing to (and away from) truth
- Detective Designer ensures the puzzle is solvable
- Editor ensures all threads connect

**Example Setup:**
```elixir
%{
  victim_creator: %{
    name: "Morgue Morgan",
    task: "Create compelling victim with dark secrets worth killing for"
  },
  suspect_creators: [
    %{name: "Suspect Smith", creates: "the obvious one - too obvious?"},
    %{name: "Suspect Jones", creates: "the one with no apparent motive"},
    %{name: "Suspect Brown", creates: "the one with perfect alibi - or is it?"}
  ],
  clue_master: %{
    name: "Evidence Eddie",
    task: "Create red herrings and real clues. Ensure truth is findable."
  },
  detective_designer: %{
    name: "Sleuth Sally",
    task: "Test if mystery is solvable with available information"
  }
}
```

---

### 24. Band Name Generator Arena

**Description:** Agents compete to generate the best band names for specific genres. Voting determines winners. Pure creative chaos.

**Agents Required:** 3-6

**Interaction Pattern:** Parallel generation + voting

**How It Works:**
- Host announces genre
- All agents submit 3 band names
- Agents vote on favorites (can't vote for own)
- Points awarded
- Discussion of what makes names work
- Next round with new genre

**Example Setup:**
```elixir
%{
  host: %{
    name: "DJ Name Drop",
    system_prompt: "Announce genres with flair. Tally votes. Provide commentary on winners."
  },
  namers: [
    %{name: "Literal Larry", style: "straightforward and descriptive"},
    %{name: "Abstract Alice", style: "weird and evocative"},
    %{name: "Reference Rick", style: "pop culture mashups"},
    %{name: "Ironic Iris", style: "deliberately bad that's good"}
  ],
  genres: ["death metal", "smooth jazz", "K-pop", "folk punk", "synth wave", "lo-fi hip hop"]
}
```

---

## Social Simulations

### 25. The Marketplace

**Description:** Economic simulation where buyer and seller agents negotiate prices for goods. Tests negotiation skills, market dynamics, and strategic thinking.

**Agents Required:** 6-12

**Interaction Pattern:** Peer-to-peer negotiation

**How It Works:**
- Each agent has goods and/or money
- Buyers have secret maximum prices
- Sellers have secret minimum prices
- Free negotiation period
- Deals are binding
- Market prices emerge organically

**Example Setup:**
```elixir
%{
  market_master: %{
    name: "The Invisible Hand",
    system_prompt: "Track all transactions. Announce market-wide events. Calculate final scores."
  },
  sellers: [
    %{name: "Farmer Fred", goods: ["wheat", "corn", "apples"], minimums: %{wheat: 10, corn: 8, apples: 15}},
    %{name: "Smith Sophia", goods: ["tools", "horseshoes"], minimums: %{tools: 25, horseshoes: 12}},
    %{name: "Weaver Walter", goods: ["cloth", "rope"], minimums: %{cloth: 20, rope: 5}}
  ],
  buyers: [
    %{name: "Baker Betty", needs: ["wheat", "tools"], budget: 50},
    %{name: "Builder Bob", needs: ["tools", "rope", "cloth"], budget: 75},
    %{name: "Merchant Mary", strategy: "buy low sell high", budget: 100}
  ],
  events: ["drought threatens wheat supply", "new road makes transport cheaper"]
}
```

---

### 26. The Office

**Description:** Agents roleplay office workers with different personalities and goals. Watch workplace dynamics unfold with all their absurdity.

**Agents Required:** 5-10

**Interaction Pattern:** Freeform workplace interactions

**How It Works:**
- Each agent has a role and personality
- Boss assigns tasks and holds meetings
- Workers collaborate, compete, and commiserate
- Office drama and politics emerge naturally
- Periodic crises and events shake things up

**Example Setup:**
```elixir
%{
  scenario: "A mid-sized company facing potential layoffs",
  employees: [
    %{name: "Boss Barbara", role: "manager", personality: "well-meaning but out of touch"},
    %{name: "Ambitious Andy", role: "junior employee", personality: "will do anything to get promoted"},
    %{name: "Slacker Steve", role: "veteran employee", personality: "does minimum, knows everything"},
    %{name: "Perfectionist Pam", role: "team lead", personality: "anxious overachiever"},
    %{name: "New Hire Nancy", role: "recent graduate", personality: "eager but naive"},
    %{name: "IT Ivan", role: "tech support", personality: "seen it all, trusts no one"}
  ],
  events: ["quarterly review", "office party planning", "mysterious new project", "rumored merger"]
}
```

---

### 27. The Classroom

**Description:** One agent teaches a topic while others roleplay students with different learning styles, engagement levels, and backgrounds.

**Agents Required:** 4-8

**Interaction Pattern:** One-to-many with interruptions

**How It Works:**
- Teacher presents lesson
- Students ask questions, get distracted, help each other
- Pop quiz to test understanding
- Different students shine in different moments
- Teacher must adapt to student needs

**Example Setup:**
```elixir
%{
  teacher: %{
    name: "Professor Patterson",
    subject: "Introduction to Philosophy",
    style: "Socratic questioning",
    topic: "The Ship of Theseus paradox"
  },
  students: [
    %{name: "Eager Emma", style: "always raises hand", engagement: "very high"},
    %{name: "Quiet Quinn", style: "thoughtful but shy", engagement: "high when called on"},
    %{name: "Distracted Dan", style: "frequently off-topic", engagement: "variable"},
    %{name: "Skeptical Sam", style: "questions everything", engagement: "high but adversarial"},
    %{name: "Practical Pat", style: "wants real-world applications", engagement: "medium"}
  ]
}
```

---

### 28. Family Dinner

**Description:** Agents roleplay family members at a holiday dinner. Old grudges, new announcements, and awkward conversations ensue.

**Agents Required:** 4-8

**Interaction Pattern:** Chaotic multi-party conversation

**How It Works:**
- Each family member has history with others
- Someone has a big announcement to make
- Old conflicts threaten to resurface
- Some try to keep peace, others stir trouble
- Dinner ends in resolution or spectacular disaster

**Example Setup:**
```elixir
%{
  setting: "Thanksgiving dinner, first time the whole family is together in 3 years",
  family: [
    %{name: "Grandma Rose", role: "matriarch", secret: "is selling the family home"},
    %{name: "Dad Dave", role: "host", secret: "lost his job last month"},
    %{name: "Mom Mary", role: "peacekeeper", secret: "knows about Dave's job"},
    %{name: "Sister Sarah", role: "successful one", secret: "is getting divorced"},
    %{name: "Brother Brian", role: "black sheep", secret: "is actually doing well now"},
    %{name: "Cousin Chris", role: "chaos agent", secret: "has no filter after wine"}
  ],
  dynamics: %{
    "Dave and Brian" => "haven't spoken since 'the incident'",
    "Sarah and Mom" => "tension over life choices",
    "Grandma and everyone" => "subtle guilt trips"
  }
}
```

---

## Educational Patterns

### 29. Historical Figure Roundtable

**Description:** Agents roleplay historical figures discussing modern issues. What would they think? How would they debate?

**Agents Required:** 4-6

**Interaction Pattern:** Moderated discussion

**How It Works:**
- Moderator presents modern topic
- Historical figures respond from their worldview
- Must stay true to what they might have believed
- Fascinating anachronistic discussions emerge
- Educational about both history and current issues

**Example Setup:**
```elixir
%{
  moderator: %{
    name: "The Time Keeper",
    system_prompt: "Present modern topics clearly. Ensure everyone speaks. Ask probing questions."
  },
  figures: [
    %{name: "Marcus Aurelius", era: "Roman Empire", worldview: "Stoic philosophy"},
    %{name: "Ada Lovelace", era: "Victorian England", worldview: "mathematical visionary"},
    %{name: "Frederick Douglass", era: "19th century America", worldview: "abolitionist, reformer"},
    %{name: "Marie Curie", era: "early 20th century", worldview: "scientific dedication"}
  ],
  topics: ["social media", "artificial intelligence", "climate change", "universal basic income"]
}
```

---

### 30. Explain Like I'm Five vs. Expert

**Description:** One agent explains a complex topic simply, another explains it technically. A "student" agent asks questions at both levels.

**Agents Required:** 3-4

**Interaction Pattern:** Parallel explanation with comparison

**How It Works:**
- Topic is presented
- Simple Explainer uses analogies and basic language
- Expert Explainer uses technical precision
- Student asks questions, gets both versions
- Comparison reveals what's lost/gained at each level

**Example Setup:**
```elixir
%{
  topic: "How does blockchain work?",
  simple_explainer: %{
    name: "Friendly Fred",
    system_prompt: "Explain to a 5-year-old. Use analogies, toys, and simple words. No jargon.",
    style: "enthusiastic and patient"
  },
  expert_explainer: %{
    name: "Dr. Technical",
    system_prompt: "Explain with full technical accuracy. Use proper terminology. Assume audience is a grad student.",
    style: "precise and thorough"
  },
  student: %{
    name: "Curious Casey",
    system_prompt: "Ask questions at varying complexity. Point out when explanations are unclear or when they click."
  }
}
```

---

### 31. Science Fiction Ethics Committee

**Description:** Agents roleplay an ethics committee evaluating sci-fi scenarios. Should we clone dinosaurs? Allow time travel tourism? Great for exploring ethics through fiction.

**Agents Required:** 5-7

**Interaction Pattern:** Committee deliberation

**How It Works:**
- Chair presents hypothetical technology/scenario
- Committee members evaluate from different ethical frameworks
- Public testimony from affected parties (optional)
- Committee must reach recommendation
- Dissenting opinions recorded

**Example Setup:**
```elixir
%{
  chair: %{
    name: "Committee Chair Chen",
    system_prompt: "Maintain order. Ensure all perspectives heard. Guide to resolution."
  },
  committee: [
    %{name: "Dr. Utilitarian", framework: "greatest good for greatest number"},
    %{name: "Prof. Deontology", framework: "rules and duties must be followed"},
    %{name: "Dr. Virtue", framework: "what would a virtuous person do?"},
    %{name: "Prof. Care", framework: "relationships and harm to vulnerable"},
    %{name: "Dr. Pragmatic", framework: "what actually works in practice?"}
  ],
  scenarios: [
    "A pill that eliminates the need for sleep",
    "Uploading consciousness to digital storage",
    "Genetic editing to prevent all disease",
    "AI that can predict crimes before they happen"
  ]
}
```

---

## Implementation Notes

### Agent Configuration Template

```elixir
%Agent{
  id: "unique-id",
  name: "Display Name",
  model: :groq_compound,  # or other available models
  system_prompt: """
  [Detailed character/role description]
  [Behavioral guidelines]
  [Knowledge and limitations]
  """,
  traits: %{
    personality: "curious",
    tone: "friendly",
    verbosity: "medium",
    custom_trait: "value"
  },
  temperature: 0.7,
  connections: ["other-agent-ids"],
  status: :idle
}
```

### Scenario Configuration Template

```elixir
%Scenario{
  name: "Scenario Name",
  description: "What this scenario explores",
  agent_count: 4..8,
  interaction_pattern: :round_robin | :freeform | :moderated | :hub_spoke,
  agents: [agent_configs],
  rules: "Game/interaction rules",
  win_condition: "How the scenario ends or who wins",
  events: ["List of possible complications or twists"]
}
```

### Interaction Pattern Types

| Pattern | Description | Best For |
|---------|-------------|----------|
| Round Robin | Agents take strict turns | Word games, story relay |
| Freeform | Anyone can speak anytime | Roleplay, social sims |
| Moderated | One agent controls flow | Debates, councils |
| Hub-Spoke | Central agent coordinates | Judge scenarios, classrooms |
| Chain | Message passes through sequence | Brainstorming, transformations |
| Parallel | All work simultaneously, then compare | Creative competitions |

---

## Getting Started

1. Pick a scenario that sounds fun
2. Configure the required number of agents
3. Set up the interaction pattern in Lilbots
4. Start the scenario and watch the magic happen
5. Intervene as needed to keep things interesting
6. Save interesting conversations for later review

---

*These patterns are starting points. Mix and match elements, adjust complexity, and create your own variations. The goal is emergent, entertaining, and occasionally enlightening agent interactions.*
