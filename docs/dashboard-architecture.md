# Dashboard LiveView Architecture

## UI Layout

```
+===========================================================================+
|  HEADER                                                                    |
|  Logo / Title / Connection Status / UTC Clock / Help [?]                  |
+===========================================================================+
|  STATUS BAR                                                                |
|  [Agent Count 0-10]  IDLE:4  PROC:0  ERR:0  COST: $0.0042 | 847 tok     |
|  [+ SPAWN]  [+ CONFIG NEW]  [M META]  [X PURGE]                          |
+===================================+=======================================+
|  LEFT COLUMN (2/3)                |  RIGHT COLUMN (1/3)                   |
|                                   |                                       |
|  ACTIVE UNITS                     |  UNIT CONFIG (sidebar)                |
|  +------+ +------+ +------+      |  +----------------------------------+ |
|  |Agent1| |Agent2| |Agent3|      |  | UNIT ID: a001                    | |
|  |      | |      | |      |      |  | Apply Preset: [dropdown]         | |
|  | name | | name | | name |      |  | Designation: [input]             | |
|  |model | |model | |model |      |  | Model: [select]                  | |
|  |status| |status| |status|      |  | Group: [select]                  | |
|  |traits| |traits| |traits|      |  | System Directive: [textarea]     | |
|  |conns | |conns | |conns |      |  | Entropy: [slider 0-2]            | |
|  |resp  | |resp  | |resp  |      |  | [!] CLEAR MEMORY BUFFER          | |
|  |      | |      | |      |      |  | Conversation History...          | |
|  |[SEL][CLR][MSG][X]|      |      |  +----------------------------------+ |
|  +------+ +------+ +------+      |                                       |
|  +------+                        |  COST TRACKING                        |
|  |Agent4|                        |  +----------------------------------+ |
|  +------+                        |  | Total: $0.0234                   | |
|                                   |  | Tokens: 5.4k tok                | |
|  Wire Overlay (SVG cables)       |  | [~sparkline graph~~~~~~~~~]     | |
|  connects agent cards visually   |  | a001: ===== $0.012              | |
|                                   |  | a002: ==== $0.011               | |
|                                   |  +----------------------------------+ |
|  BROADCAST                        |                                       |
|  +-------------------------------+  DIAGNOSTICS                          |
|  | Fleet Prompt: [toggle] [text] |  +----------------------------------+ |
|  | Group: [select] [text]        |  | Uptime, Build, Agent count...    | |
|  | Message: [textarea]           |  +----------------------------------+ |
|  | [RUN STEP]                    |                                       |
|  +-------------------------------+                                       |
|                                   |                                       |
|  RESULTS                          |                                       |
|  +-------------------------------+                                       |
|  | a001 OK 234ms  [expand] [copy]|                                       |
|  | a002 OK 567ms  [expand] [copy]|                                       |
|  | a003 ERR       [expand]       |                                       |
|  | [CLEAR RESULTS]               |                                       |
|  +-------------------------------+                                       |
+===================================+=======================================+
```

## Data Flow: Broadcast Step

```
 User types message, clicks [RUN STEP]
           |
           v
 handle_event("run_step")
   assigns stepping=true, sends {:run_step, msg}
           |
           v
 handle_info({:run_step, msg})
   |
   +-- Subscribe to "agent:<id>" for each agent
   +-- Init streaming_responses{}, token_buffer{}, stream_complete
   |
   +-- For each agent (parallel):
       Agent.chat_stream(id, msg, prompt_prefix: fleet+group)
           |
           v
     Agent GenServer (agent.ex)
       |
       +-- Spawns supervised Task
       +-- Broadcasts {:agent_status, id, :thinking}
       |
       +-- Task calls LLM.chat_stream(model, messages, opts, pid)
           |
           v
         Groq/OpenAI API (SSE stream)
           |
           +-- {:llm_token, ref, token}  (per token)
           |     |
           |     v
           |   Agent broadcasts {:agent_token, id, token}
           |     |
           |     v
           |   LiveView handle_info({:agent_token, id, token})
           |     +-- Buffers in token_buffer[id]
           |     +-- Schedules :flush_tokens (50ms debounce)
           |
           +-- :flush_tokens fires every ~50ms
           |     +-- Merges buffer -> streaming_responses
           |     +-- Clears buffer, triggers re-render
           |     +-- UI shows live typing effect
           |
           +-- {:llm_done, ref, text, metrics}
                 |
                 v
               Agent broadcasts:
                 {:agent_stream_done, id, text, metrics}
                 {:agent_responded, state}
                 |
                 +---------> CostTracker (listens on "agents")
                 |             +-- Computes $ from metrics + pricing table
                 |             +-- Updates ETS :lilbots_costs
                 |             +-- Broadcasts {:cost_updated, summary} on "costs"
                 |
                 v
               LiveView handle_info({:agent_stream_done, ...})
                 +-- Moves text to step_results[id] (final)
                 +-- Records step_timings[id] = duration_ms
                 +-- Adds id to stream_complete set
                 +-- If all done:
                       stepping=false, unsubscribe, clear buffers
                       UI shows final results
```

## Data Flow: Agent-to-Agent Communication

```
  Agent A sends message to Agent B
  (via Agent.send_to/3 or topology-driven forwarding)
          |
          v
  Agent B receives {:agent_message, from_id, from_name, msg}
    |
    +-- Validates from_id in connections list
    +-- Checks conversation_depth < 10 (loop guard)
    +-- Validates topology_allows_message? (chain/ring/star rules)
    +-- Increments conversation_depth
    |
    +-- Spawns Task: chat_sync with contextualized prompt
          |
          v
        Gets response from LLM
          |
          v
        Determines response_targets from topology:
          +-- broadcast: reply to sender
          +-- chain:     forward to next in chain
          +-- ring:      forward to next (wraps A->B->C->A)
          +-- star:      hub->all spokes / spoke->hub
          |
          v
        Agent.send_to(B, target, response)  -- cycle continues
          |
          +-- Stops when depth >= 10 or no valid targets
```

## Socket Assigns

```
  CORE STATE
  +-----------------------+----------------------------------------+
  | agents                | [%Agent{}, ...] sorted by ID           |
  | selected_agent        | "a001" | nil                           |
  | max_agents            | 10 (constant)                          |
  +-----------------------+----------------------------------------+

  AGENT CREATION
  +-----------------------+----------------------------------------+
  | show_new_agent_form   | true | false                           |
  | new_agent             | %{name, model, system_prompt, temp}    |
  +-----------------------+----------------------------------------+

  BROADCAST & STREAMING
  +-----------------------+----------------------------------------+
  | step_message          | "user broadcast text"                  |
  | stepping              | true while broadcast executing         |
  | step_results          | %{agent_id => {:ok, text} | {:error}}  |
  | step_timings          | %{agent_id => duration_ms}             |
  | streaming_responses   | %{agent_id => "partial text..."}       |
  | token_buffer          | %{agent_id => "unbuffered tokens"}     |
  | stream_complete       | MapSet of finished agent IDs           |
  | flush_pending         | true if timer scheduled                |
  +-----------------------+----------------------------------------+

  FLEET & GROUPS
  +-----------------------+----------------------------------------+
  | fleet_config          | %{fleet_prompt, groups, agent_groups}  |
  | available_groups      | ["Team A", "Debaters", ...]            |
  +-----------------------+----------------------------------------+

  VISUALIZATION
  +-----------------------+----------------------------------------+
  | wire_positions        | %{agent_id => %{x, y}}                |
  | wires_in_front        | true | false (z-index toggle)          |
  +-----------------------+----------------------------------------+

  COST TRACKING
  +-----------------------+----------------------------------------+
  | global_cost           | %{total_cost, total_tokens,            |
  |                       |   per_agent: %{}, data_points: []}     |
  +-----------------------+----------------------------------------+

  TUTORIAL
  +-----------------------+----------------------------------------+
  | show_tutorial         | true | false                           |
  | tutorial_step         | 1..10                                  |
  +-----------------------+----------------------------------------+
```

## Event Handlers

```
  AGENT MANAGEMENT          CONFIGURATION            BROADCAST
  +-----------------------+ +----------------------+ +--------------------+
  | spawn_agent           | | update_agent         | | update_step_message|
  | show_new_form         | | apply_preset         | | run_step           |
  | hide_new_form         | | clear_history        | | clear_results      |
  | update_new_agent      | | set_agent_topology   | | toggle_output      |
  | select_preset         | | reset_conv_depth     | +--------------------+
  | create_agent          | +----------------------+
  | remove_agent          |                          FLEET/GROUPS
  | clear_all             | CONNECTIONS              +--------------------+
  | select_agent          | +----------------------+ | update_fleet_prompt|
  | deselect_agent        | | connect_agents       | | toggle_fleet_prompt|
  +-----------------------+ | disconnect_agents    | | assign_agent_group |
                            | send_agent_message   | | update_group_prompt|
  UI CONTROLS               +----------------------+ | toggle_group       |
  +-----------------------+                          +--------------------+
  | toggle_sidebar        | WIRES
  | close_sidebar         | +----------------------+
  | wire_positions_updated| | toggle_wires_layer   |
  | show/hide_tutorial    | +----------------------+
  | tutorial_next/prev    |
  +-----------------------+
```

## PubSub Topics

```
  "agents" (global)           "agent:<id>" (per-agent)     "costs"
  +------------------------+  +------------------------+   +------------------+
  | :agent_created         |  | :agent_token           |   | :cost_updated    |
  | :agent_updated         |  | :agent_stream_done     |   |   total_cost     |
  | :agent_removed         |  | :agent_stream_error    |   |   total_tokens   |
  | :agent_responded       |  | :agent_message         |   |   per_agent{}    |
  | :agent_status          |  +------------------------+   |   data_points[]  |
  | :agent_error           |  (subscribed dynamically      +------------------+
  | :cost_event            |   during broadcast only)
  | :message_sent          |
  | :message_received      |
  +------------------------+
```

## Module Dependencies

```
  dashboard_live.ex
    |
    +-- alias Lilbots.Agent              GenServer: chat, stream, connections
    +-- alias Lilbots.AgentSupervisor    DynamicSupervisor: spawn/stop
    +-- alias Lilbots.CostTracker        GenServer: ETS cost tracking
    +-- alias Lilbots.Fleet              Fleet/group prompt management
    +-- alias Lilbots.Presets            50+ agent persona templates
    +-- alias LilbotsWeb.Helpers.Markdown  Response rendering
    |
    +-- import Components.CostDisplay   cost_badge, cost_sparkline, cost_summary_panel
    +-- import Components.Wire          wire_overlay, SVG cable rendering
    |
    +-- JS Hooks
        +-- WireTracker                 Tracks agent card DOM positions
        +-- Tutorial                    Step highlighting via data-tutorial attrs
```

## Connection Topologies

```
  BROADCAST (default)       CHAIN (A->B->C)
  A <---> B                 A ---> B ---> C
  A <---> C                 (forward only, stops at end)
  B <---> C

  RING (A->B->C->A)         STAR (hub + spokes)
  A ---> B                       B
  B ---> C                       |
  C ---> A                   C---A---D
  (wraps around)                 |
                                 E
                           (hub=A, all spokes talk through A)

  Depth limit: 10 messages per chain (prevents infinite loops)
```
