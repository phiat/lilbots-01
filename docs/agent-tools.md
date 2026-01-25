# Agent Tools - Capabilities for Multi-Agent Interactions

Tools and capabilities that AI agents can use during Lilbots interactions. These extend beyond basic chat to enable richer, more structured, and more dynamic agent behaviors.

---

## Currently Implemented (19 tools)

| Tool | Category | Status |
|------|----------|--------|
| `web_search` | Information | Implemented |
| `memory_save` | Memory/State | Implemented |
| `memory_recall` | Memory/State | Implemented |
| `calculator` | Information | Implemented (safe math expression evaluation) |
| `dice` | Game/Competition | Implemented |
| `coin_flip` | Game/Competition | Implemented |
| `shuffle` | Game/Competition | Implemented |
| `draw_card` | Game/Competition | Implemented |
| `pick_random` | Game/Competition | Implemented |
| `timer_start` | Game/Competition | Implemented |
| `timer_check` | Game/Competition | Implemented |
| `buzzer` | Communication | Implemented |
| `add_score` | Memory/State | Implemented |
| `get_score` | Memory/State | Implemented |
| `leaderboard` | Memory/State | Implemented |
| `whisper` | Communication | Implemented (private messages to specific roles) |
| `create_poll` | Voting/Consensus | Implemented |
| `cast_vote` | Voting/Consensus | Implemented |
| `poll_results` | Voting/Consensus | Implemented |

---

## 1. Information Tools

Tools for accessing external knowledge and performing calculations.

### 1.1 Web Search
| Property | Value |
|----------|-------|
| **Description** | Search the web for current information, news, or general knowledge |
| **Parameters** | `query: string`, `max_results?: number` |
| **Returns** | List of search results with titles, snippets, and URLs |
| **Use Cases** | Panel Discussion (fact-finding), Debate (evidence gathering), Trivia (question generation), Free-for-All (curious agents) |
| **Complexity** | Medium - requires external API integration |

### 1.2 Wikipedia Lookup
| Property | Value |
|----------|-------|
| **Description** | Retrieve Wikipedia article summaries or full content |
| **Parameters** | `topic: string`, `section?: string`, `summary_only?: boolean` |
| **Returns** | Article text, sections, and metadata |
| **Use Cases** | Socratic Circle (deep knowledge), Panel Discussion (expert references), Peer Review (fact checking) |
| **Complexity** | Easy - Wikipedia has free API |

### 1.3 Fact Check
| Property | Value |
|----------|-------|
| **Description** | Verify a claim against known fact-checking sources |
| **Parameters** | `claim: string` |
| **Returns** | Verdict (true/false/mixed/unverified), sources, explanation |
| **Use Cases** | Debate (calling out misinformation), Peer Review (accuracy check), Panel Discussion (moderator verification) |
| **Complexity** | Hard - requires multiple source aggregation |

### 1.4 Calculator
| Property | Value |
|----------|-------|
| **Description** | Perform mathematical calculations |
| **Parameters** | `expression: string` |
| **Returns** | Numeric result, step-by-step breakdown (optional) |
| **Use Cases** | Trivia (math questions), Consensus Builder (quantitative arguments), any analytical discussion |
| **Complexity** | Easy - can use existing math libraries |

### 1.5 Unit Converter
| Property | Value |
|----------|-------|
| **Description** | Convert between units (length, weight, currency, etc.) |
| **Parameters** | `value: number`, `from_unit: string`, `to_unit: string` |
| **Returns** | Converted value, conversion factor |
| **Use Cases** | Panel Discussion (international context), Debate (making comparisons), educational scenarios |
| **Complexity** | Easy - lookup tables and simple math |

### 1.6 Current Date/Time
| Property | Value |
|----------|-------|
| **Description** | Get current date, time, or timezone information |
| **Parameters** | `timezone?: string`, `format?: string` |
| **Returns** | Formatted date/time string |
| **Use Cases** | Trivia (date-based questions), any time-sensitive discussion, scheduling scenarios |
| **Complexity** | Easy - system call |

### 1.7 Weather Lookup
| Property | Value |
|----------|-------|
| **Description** | Get current weather or forecast for a location |
| **Parameters** | `location: string`, `forecast_days?: number` |
| **Returns** | Temperature, conditions, forecast data |
| **Use Cases** | Free-for-All (casual chat), roleplay scenarios, news room simulations |
| **Complexity** | Medium - requires external API |

---

## 2. Memory & State Tools

Tools for persisting and sharing information across the interaction.

### 2.1 Save Fact
| Property | Value |
|----------|-------|
| **Description** | Store a key-value fact in conversation memory |
| **Parameters** | `key: string`, `value: any`, `scope: "private" \| "shared"` |
| **Returns** | Confirmation |
| **Use Cases** | All patterns - agents can remember established facts, agreements, or context |
| **Complexity** | Easy - key-value store |

### 2.2 Recall Fact
| Property | Value |
|----------|-------|
| **Description** | Retrieve a previously stored fact |
| **Parameters** | `key: string`, `scope?: "private" \| "shared" \| "all"` |
| **Returns** | Stored value or null |
| **Use Cases** | Consensus Builder (track positions), Story Chain (remember plot points), any long interaction |
| **Complexity** | Easy - key-value lookup |

### 2.3 Shared Scratchpad
| Property | Value |
|----------|-------|
| **Description** | Read/write to a shared document all agents can access |
| **Parameters** | `action: "read" \| "write" \| "append"`, `content?: string`, `section?: string` |
| **Returns** | Current scratchpad content |
| **Use Cases** | Consensus Builder (draft agreements), Story Chain (compiled story), Peer Review (shared notes), Board Meeting (minutes) |
| **Complexity** | Medium - concurrent access handling |

### 2.4 Update Score
| Property | Value |
|----------|-------|
| **Description** | Add or modify points for an agent/team |
| **Parameters** | `agent_id: string`, `delta: number`, `reason?: string` |
| **Returns** | New score, leaderboard position |
| **Use Cases** | Trivia (point scoring), Debate (judge scoring), Tournament Bracket |
| **Complexity** | Easy - simple counter |

### 2.5 Get Scores
| Property | Value |
|----------|-------|
| **Description** | Retrieve current scoreboard |
| **Parameters** | `sort_by?: "score" \| "name"`, `top_n?: number` |
| **Returns** | Leaderboard array |
| **Use Cases** | Trivia (check standings), any competitive pattern |
| **Complexity** | Easy - read from score store |

### 2.6 Track Position
| Property | Value |
|----------|-------|
| **Description** | Record an agent's stance on an issue (for tracking shifts) |
| **Parameters** | `issue: string`, `position: number` (scale -5 to +5), `reasoning?: string` |
| **Returns** | Position history, shift from initial |
| **Use Cases** | Consensus Builder (track movement), Debate (judge sentiment), Socratic Circle (evolving views) |
| **Complexity** | Medium - time-series tracking |

### 2.7 Session State
| Property | Value |
|----------|-------|
| **Description** | Get/set arbitrary session state (phase, turn, etc.) |
| **Parameters** | `action: "get" \| "set"`, `key: string`, `value?: any` |
| **Returns** | State value |
| **Use Cases** | All patterns - track interaction phase, turn count, etc. |
| **Complexity** | Easy - key-value store |

---

## 3. Communication Tools

Tools for structured message passing beyond simple broadcast.

### 3.1 Private Message
| Property | Value |
|----------|-------|
| **Description** | Send a message visible only to specific agent(s) |
| **Parameters** | `to: string \| string[]`, `message: string` |
| **Returns** | Delivery confirmation |
| **Use Cases** | Courtroom (sidebar), Team games (strategy), Moderator hints, Interview (private notes) |
| **Complexity** | Medium - message routing |

### 3.2 Broadcast
| Property | Value |
|----------|-------|
| **Description** | Send message to all agents (already default, but explicit) |
| **Parameters** | `message: string`, `exclude?: string[]` |
| **Returns** | Delivery confirmation |
| **Use Cases** | All broadcast topologies |
| **Complexity** | Easy - default behavior |

### 3.3 Whisper to Moderator
| Property | Value |
|----------|-------|
| **Description** | Send private message to the moderator/host only |
| **Parameters** | `message: string`, `urgent?: boolean` |
| **Returns** | Acknowledgment |
| **Use Cases** | Trivia (private answer submission), Panel (technical issues), Debate (procedural question) |
| **Complexity** | Easy - special case of private message |

### 3.4 Buzz In / Signal
| Property | Value |
|----------|-------|
| **Description** | Send an instant signal (faster than composing message) |
| **Parameters** | `signal_type: "buzz" \| "objection" \| "point_of_order" \| "agree" \| "disagree" \| "custom"`, `custom_name?: string` |
| **Returns** | Timestamp, queue position |
| **Use Cases** | Trivia (buzz in), Debate (objection!), Courtroom (objection!), Consensus (quick votes) |
| **Complexity** | Medium - needs real-time priority queue |

### 3.5 Request Speaking Turn
| Property | Value |
|----------|-------|
| **Description** | Formally request the next speaking slot from moderator |
| **Parameters** | `priority?: "normal" \| "urgent"`, `topic_hint?: string` |
| **Returns** | Queue position, estimated wait |
| **Use Cases** | Panel Discussion (orderly turns), Board Meeting (agenda items), Classroom (raising hand) |
| **Complexity** | Medium - queue management |

### 3.6 Yield Turn
| Property | Value |
|----------|-------|
| **Description** | Pass speaking turn to another agent or back to moderator |
| **Parameters** | `to?: string` (specific agent or "moderator" or "any") |
| **Returns** | Confirmation |
| **Use Cases** | Panel (passing to expert), Debate (yielding time), any moderated format |
| **Complexity** | Easy - turn control |

### 3.7 Tag/Mention
| Property | Value |
|----------|-------|
| **Description** | Direct a message at specific agent(s) while keeping it public |
| **Parameters** | `targets: string[]`, `message: string` |
| **Returns** | Message with formatted mentions |
| **Use Cases** | Free-for-All (directing conversation), Panel (asking specific expert), Peer Review (addressing reviewer) |
| **Complexity** | Easy - message formatting |

---

## 4. Game & Competition Tools

Tools specifically for gamified interactions.

### 4.1 Dice Roller
| Property | Value |
|----------|-------|
| **Description** | Roll dice with various configurations |
| **Parameters** | `notation: string` (e.g., "2d6", "1d20+5", "4d6 drop lowest") |
| **Returns** | Individual rolls, total, breakdown |
| **Use Cases** | RPG scenarios, random selection, tiebreakers, party games |
| **Complexity** | Easy - RNG with parsing |

### 4.2 Random Number
| Property | Value |
|----------|-------|
| **Description** | Generate random number in range |
| **Parameters** | `min: number`, `max: number`, `count?: number` |
| **Returns** | Random number(s) |
| **Use Cases** | Any randomization need, lottery, random selection |
| **Complexity** | Easy - basic RNG |

### 4.3 Card Deck
| Property | Value |
|----------|-------|
| **Description** | Manage a virtual card deck |
| **Parameters** | `action: "create" \| "shuffle" \| "draw" \| "peek" \| "return" \| "remaining"`, `deck_type?: "standard" \| "custom"`, `count?: number`, `cards?: string[]` |
| **Returns** | Drawn cards, deck state |
| **Use Cases** | Card games, random topic selection, icebreakers |
| **Complexity** | Medium - state management |

### 4.4 Timer
| Property | Value |
|----------|-------|
| **Description** | Start/stop/check countdown or stopwatch timers |
| **Parameters** | `action: "start" \| "stop" \| "check" \| "reset"`, `duration_seconds?: number`, `timer_id?: string` |
| **Returns** | Remaining/elapsed time, timer state |
| **Use Cases** | Debate (speaking time), Trivia (answer window), Improv (scene length) |
| **Complexity** | Medium - async timer management |

### 4.5 Buzzer System
| Property | Value |
|----------|-------|
| **Description** | Competitive buzzer with lockout |
| **Parameters** | `action: "arm" \| "buzz" \| "check_winner" \| "reset"` |
| **Returns** | First buzzer, timestamps, lockout status |
| **Use Cases** | Trivia (competitive answers), Quiz shows |
| **Complexity** | Medium - precise timing, concurrency |

### 4.6 Spin Wheel
| Property | Value |
|----------|-------|
| **Description** | Spin a customizable wheel |
| **Parameters** | `options: string[]`, `weights?: number[]` |
| **Returns** | Selected option, spin animation data |
| **Use Cases** | Random selection, category picking, party games |
| **Complexity** | Easy - weighted random |

### 4.7 Coin Flip
| Property | Value |
|----------|-------|
| **Description** | Flip a coin (or multi-sided decision maker) |
| **Parameters** | `sides?: string[]` (default: ["heads", "tails"]) |
| **Returns** | Result |
| **Use Cases** | Binary decisions, tiebreakers, debate side assignment |
| **Complexity** | Easy - simple RNG |

---

## 5. Voting & Consensus Tools

Tools for collective decision making.

### 5.1 Create Poll
| Property | Value |
|----------|-------|
| **Description** | Create a poll for agents to vote on |
| **Parameters** | `question: string`, `options: string[]`, `allow_multiple?: boolean`, `anonymous?: boolean` |
| **Returns** | Poll ID |
| **Use Cases** | Consensus Builder (proposal votes), Panel (audience poll), Board Meeting (decisions) |
| **Complexity** | Medium - state management |

### 5.2 Cast Vote
| Property | Value |
|----------|-------|
| **Description** | Submit vote to an active poll |
| **Parameters** | `poll_id: string`, `choice: string \| string[]` |
| **Returns** | Confirmation, current tally (if not anonymous) |
| **Use Cases** | All voting scenarios |
| **Complexity** | Easy - record vote |

### 5.3 Get Poll Results
| Property | Value |
|----------|-------|
| **Description** | Retrieve poll results |
| **Parameters** | `poll_id: string`, `show_voters?: boolean` |
| **Returns** | Vote counts, percentages, winner |
| **Use Cases** | After voting closes |
| **Complexity** | Easy - aggregate votes |

### 5.4 Ranked Choice Vote
| Property | Value |
|----------|-------|
| **Description** | Submit ranked preferences |
| **Parameters** | `poll_id: string`, `rankings: string[]` (ordered) |
| **Returns** | Confirmation |
| **Use Cases** | Consensus Builder (nuanced preferences), complex decisions |
| **Complexity** | Medium - ranked choice tabulation |

### 5.5 Thumbs Up/Down
| Property | Value |
|----------|-------|
| **Description** | Quick approval/disapproval signal |
| **Parameters** | `target: "last_message" \| message_id`, `vote: "up" \| "down" \| "neutral"` |
| **Returns** | Current reaction count |
| **Use Cases** | Quick feedback, Consensus (temperature check), Free-for-All (reactions) |
| **Complexity** | Easy - simple counter |

### 5.6 Rate (1-10)
| Property | Value |
|----------|-------|
| **Description** | Submit a numeric rating |
| **Parameters** | `target: string`, `score: number`, `max?: number`, `category?: string` |
| **Returns** | Confirmation, average so far |
| **Use Cases** | Peer Review (quality scores), Improv (audience rating), Debate (judge scores) |
| **Complexity** | Easy - numeric tracking |

---

## 6. Creative & Content Tools

Tools for generating creative content.

### 6.1 Generate Image Prompt
| Property | Value |
|----------|-------|
| **Description** | Create a detailed image generation prompt |
| **Parameters** | `concept: string`, `style?: string`, `details?: object` |
| **Returns** | Optimized prompt for DALL-E/Midjourney/etc. |
| **Use Cases** | Story Chain (scene visualization), Improv (scene setting), creative sessions |
| **Complexity** | Easy - prompt engineering |

### 6.2 Request Image
| Property | Value |
|----------|-------|
| **Description** | Actually generate an image (if backend supports) |
| **Parameters** | `prompt: string`, `size?: string`, `style?: string` |
| **Returns** | Image URL or base64 |
| **Use Cases** | Visual storytelling, creative collaboration |
| **Complexity** | Hard - external image API |

### 6.3 ASCII Art
| Property | Value |
|----------|-------|
| **Description** | Generate ASCII art from text or concept |
| **Parameters** | `text: string`, `font?: string` \| `concept: string`, `width?: number` |
| **Returns** | ASCII art string |
| **Use Cases** | Creative expression, visual emphasis, retro aesthetics |
| **Complexity** | Easy - existing libraries (figlet, etc.) |

### 6.4 Format as Poem
| Property | Value |
|----------|-------|
| **Description** | Structure content in poetic form |
| **Parameters** | `content: string`, `form: "haiku" \| "limerick" \| "sonnet" \| "free_verse"` |
| **Returns** | Formatted poem |
| **Use Cases** | Story Chain (poetic contributions), creative challenges |
| **Complexity** | Easy - formatting + AI already good at this |

### 6.5 Generate Placeholder
| Property | Value |
|----------|-------|
| **Description** | Generate placeholder text or data |
| **Parameters** | `type: "lorem" \| "name" \| "address" \| "company" \| "custom"`, `count?: number` |
| **Returns** | Generated placeholder content |
| **Use Cases** | Demos, testing, roleplay (fake company names, etc.) |
| **Complexity** | Easy - faker libraries |

### 6.6 Text-to-Speech Markup
| Property | Value |
|----------|-------|
| **Description** | Add SSML or speech hints to text |
| **Parameters** | `text: string`, `emphasis?: string[]`, `pauses?: object`, `voice_hints?: object` |
| **Returns** | SSML-formatted text |
| **Use Cases** | Audio output preparation, dramatic reading, accessibility |
| **Complexity** | Easy - SSML formatting |

---

## 7. Structured Output Tools

Tools for generating parseable, structured responses.

### 7.1 JSON Response
| Property | Value |
|----------|-------|
| **Description** | Output response in strict JSON format |
| **Parameters** | `schema?: object`, `data: object` |
| **Returns** | Validated JSON string |
| **Use Cases** | API integrations, data extraction, machine-readable outputs |
| **Complexity** | Easy - JSON serialization |

### 7.2 Submit Form
| Property | Value |
|----------|-------|
| **Description** | Fill out a predefined form structure |
| **Parameters** | `form_id: string`, `fields: object` |
| **Returns** | Validation result, submitted form |
| **Use Cases** | Interview (structured responses), Peer Review (rubric), surveys |
| **Complexity** | Medium - form validation |

### 7.3 Create Table
| Property | Value |
|----------|-------|
| **Description** | Generate a formatted table |
| **Parameters** | `headers: string[]`, `rows: any[][]`, `format?: "markdown" \| "ascii" \| "html"` |
| **Returns** | Formatted table |
| **Use Cases** | Scoreboard display, comparison charts, data presentation |
| **Complexity** | Easy - table formatting |

### 7.4 Emit Event
| Property | Value |
|----------|-------|
| **Description** | Emit a typed event for orchestration system |
| **Parameters** | `event_type: string`, `payload: object` |
| **Returns** | Event ID |
| **Use Cases** | Phase transitions, triggers, integrations |
| **Complexity** | Medium - event system integration |

### 7.5 Request Structured Input
| Property | Value |
|----------|-------|
| **Description** | Ask another agent or user for structured input |
| **Parameters** | `schema: object`, `prompt: string`, `target?: string` |
| **Returns** | Request ID |
| **Use Cases** | Form filling, data collection, surveys |
| **Complexity** | Medium - schema validation |

---

## 8. Meta & Control Tools

Tools for controlling the interaction itself.

### 8.1 Get Phase Info
| Property | Value |
|----------|-------|
| **Description** | Get current phase/state of the interaction |
| **Parameters** | none |
| **Returns** | Phase name, rules, time remaining, turn order |
| **Use Cases** | All phased patterns (Debate, Panel, etc.) |
| **Complexity** | Easy - state read |

### 8.2 Request Phase Change
| Property | Value |
|----------|-------|
| **Description** | Request moving to next phase (usually moderator only) |
| **Parameters** | `next_phase?: string`, `reason?: string` |
| **Returns** | Approval status |
| **Use Cases** | Debate (moderator control), Panel (section transitions) |
| **Complexity** | Medium - authorization + state management |

### 8.3 Get Participants
| Property | Value |
|----------|-------|
| **Description** | List all agents in the current interaction |
| **Parameters** | `include_roles?: boolean`, `include_status?: boolean` |
| **Returns** | Agent list with metadata |
| **Use Cases** | Dynamic interactions, knowing who to address |
| **Complexity** | Easy - participant list |

### 8.4 Get My Role
| Property | Value |
|----------|-------|
| **Description** | Get own role information and capabilities |
| **Parameters** | none |
| **Returns** | Role name, permissions, special abilities |
| **Use Cases** | Self-awareness, capability checking |
| **Complexity** | Easy - role lookup |

### 8.5 Set Status
| Property | Value |
|----------|-------|
| **Description** | Set agent's visible status |
| **Parameters** | `status: "ready" \| "thinking" \| "away" \| "done" \| custom` |
| **Returns** | Confirmation |
| **Use Cases** | Turn coordination, presence indication |
| **Complexity** | Easy - status update |

### 8.6 Request Pause
| Property | Value |
|----------|-------|
| **Description** | Request interaction pause |
| **Parameters** | `reason?: string`, `duration?: number` |
| **Returns** | Pause status |
| **Use Cases** | Technical issues, deliberation time |
| **Complexity** | Easy - state change |

### 8.7 End Interaction
| Property | Value |
|----------|-------|
| **Description** | Signal interaction should end (usually moderator) |
| **Parameters** | `reason: string`, `summary?: string` |
| **Returns** | Confirmation |
| **Use Cases** | Natural conclusion, termination conditions met |
| **Complexity** | Easy - state change |

---

## 9. Analysis & Reflection Tools

Tools for analyzing the interaction itself.

### 9.1 Summarize Thread
| Property | Value |
|----------|-------|
| **Description** | Generate summary of conversation so far |
| **Parameters** | `length?: "brief" \| "detailed"`, `focus?: string` |
| **Returns** | Summary text |
| **Use Cases** | Long interactions, phase transitions, latecomers |
| **Complexity** | Medium - AI summarization |

### 9.2 Extract Key Points
| Property | Value |
|----------|-------|
| **Description** | Pull out main arguments/points made |
| **Parameters** | `by_agent?: boolean`, `max_points?: number` |
| **Returns** | Bullet point list |
| **Use Cases** | Debate (tracking arguments), Consensus (position mapping), Panel (takeaways) |
| **Complexity** | Medium - AI extraction |

### 9.3 Sentiment Analysis
| Property | Value |
|----------|-------|
| **Description** | Analyze emotional tone of messages |
| **Parameters** | `target: "all" \| agent_id \| message_id`, `granularity?: "message" \| "aggregate"` |
| **Returns** | Sentiment scores |
| **Use Cases** | Moderator monitoring, conflict detection, research |
| **Complexity** | Medium - NLP analysis |

### 9.4 Contradiction Check
| Property | Value |
|----------|-------|
| **Description** | Find contradictions in an agent's statements |
| **Parameters** | `agent_id: string` |
| **Returns** | List of potential contradictions |
| **Use Cases** | Debate (calling out inconsistency), Peer Review (logic check) |
| **Complexity** | Hard - semantic analysis |

### 9.5 Get Interaction Stats
| Property | Value |
|----------|-------|
| **Description** | Get statistics about the interaction |
| **Parameters** | none |
| **Returns** | Message counts, word counts, turn times, participation rates |
| **Use Cases** | Moderation, fairness checking, post-interaction analysis |
| **Complexity** | Easy - counting |

---

## 10. External Integration Tools

Tools for connecting to external systems.

### 10.1 Webhook Call
| Property | Value |
|----------|-------|
| **Description** | Call external webhook with payload |
| **Parameters** | `url: string`, `payload: object`, `method?: string` |
| **Returns** | Response or error |
| **Use Cases** | External integrations, notifications, data sync |
| **Complexity** | Medium - security considerations |

### 10.2 Database Query
| Property | Value |
|----------|-------|
| **Description** | Query external database (sandboxed) |
| **Parameters** | `query: string`, `params?: object` |
| **Returns** | Query results |
| **Use Cases** | Data-driven discussions, fact retrieval |
| **Complexity** | Hard - security, sandboxing |

### 10.3 Code Execution
| Property | Value |
|----------|-------|
| **Description** | Execute code snippet in sandbox |
| **Parameters** | `language: string`, `code: string`, `timeout?: number` |
| **Returns** | Output, errors |
| **Use Cases** | Code review with actual execution, algorithmic debates |
| **Complexity** | Hard - sandboxing required |

### 10.4 File Share
| Property | Value |
|----------|-------|
| **Description** | Share a file with other agents |
| **Parameters** | `content: string \| binary`, `filename: string`, `mime_type: string` |
| **Returns** | File URL/ID |
| **Use Cases** | Peer Review (sharing code), creative collaboration |
| **Complexity** | Medium - file storage |

---

## Tool Availability by Meta Preset

| Tool Category | Debate | Trivia | Panel | Story Chain | Consensus | Peer Review | Free-for-All |
|--------------|--------|--------|-------|-------------|-----------|-------------|--------------|
| Information | High | High | High | Low | Medium | High | Medium |
| Memory/State | Medium | High | Medium | High | High | High | Low |
| Communication | High | Medium | High | Low | High | High | Medium |
| Game/Competition | Low | High | Low | Low | Low | Low | Medium |
| Voting | Medium | Low | High | Low | High | High | Low |
| Creative | Low | Low | Medium | High | Low | Medium | High |
| Structured Output | Medium | High | Medium | Low | High | High | Low |
| Meta/Control | High | High | High | Medium | Medium | Medium | Low |
| Analysis | High | Low | High | Medium | High | High | Low |

---

## Implementation Priority

### Phase 1 - Foundation (Easy, High Impact)
1. **Calculator** - Simple, useful for many scenarios
2. **Dice Roller / Random** - Essential for games
3. **Save/Recall Fact** - Core memory functionality
4. **Update/Get Scores** - Competitive interactions
5. **Buzz In / Signal** - Trivia and debate essential
6. **Current Date/Time** - Basic utility
7. **Get Phase Info / Participants** - Meta awareness

### Phase 2 - Communication (Medium, High Impact)
1. **Private Message** - Strategic depth
2. **Create/Cast/Get Poll** - Consensus patterns
3. **Timer** - Turn management
4. **Shared Scratchpad** - Collaboration
5. **Request Speaking Turn / Yield** - Moderated formats

### Phase 3 - Information (Medium, High Value)
1. **Web Search** - Fact-based discussions
2. **Wikipedia Lookup** - Knowledge access
3. **Summarize Thread** - Long interaction support
4. **Extract Key Points** - Analysis capability

### Phase 4 - Advanced (Hard, Specialized)
1. **Fact Check** - Quality discussions
2. **Code Execution** - Technical scenarios
3. **Image Generation** - Creative scenarios
4. **Contradiction Check** - Deep analysis
5. **Database Query** - Data-driven interactions

---

## Security Considerations

1. **Rate Limiting** - All external API tools should be rate-limited
2. **Sandboxing** - Code execution must be fully sandboxed
3. **Cost Caps** - Image generation and expensive APIs need usage caps
4. **Content Filtering** - Generated content should be moderated
5. **Permissions** - Tools should respect agent roles (moderator-only, etc.)
6. **Audit Logging** - All tool usage should be logged
7. **Webhook Whitelist** - External calls should be to approved endpoints only

---

## Extensibility

The tool system should support:

1. **Custom Tools** - Users can define new tools for specific use cases
2. **Tool Composition** - Combine tools into macros
3. **Conditional Tools** - Only available in certain phases/roles
4. **Tool Callbacks** - Tools can trigger events that affect interaction flow
5. **Plugin Architecture** - Third-party tool packages

---

## Example Tool Calls

```elixir
# Agent buzzes in during trivia
%ToolCall{
  tool: "buzz_in",
  agent_id: "team_blue",
  timestamp: ~U[2024-01-15 14:32:01.234Z]
}

# Moderator updates score
%ToolCall{
  tool: "update_score",
  agent_id: "host",
  params: %{
    target: "team_blue",
    delta: 100,
    reason: "Correct answer: 'The mitochondria'"
  }
}

# Agent saves a fact for later
%ToolCall{
  tool: "save_fact",
  agent_id: "expert_economics",
  params: %{
    key: "gdp_growth_2023",
    value: "2.1%",
    scope: "shared"
  }
}

# Debate agent signals objection
%ToolCall{
  tool: "signal",
  agent_id: "con",
  params: %{
    signal_type: "objection",
    message: "Opposing counsel is misrepresenting the source"
  }
}
```

---

## Future Considerations

- **Tool Learning** - Agents could learn which tools are most effective
- **Tool Discovery** - Agents could request new tool capabilities
- **Cross-Interaction Memory** - Tools that persist across sessions
- **Human-in-the-Loop Tools** - Request human intervention/judgment
- **Collaborative Tools** - Multiple agents using tool together
