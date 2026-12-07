local Catalog = {}

Catalog.Difficulties = table.freeze({
	Recruit = table.freeze({ level = 1, damage = 0.65, response = 0.8, guidance = true }),
	Operator = table.freeze({ level = 2, damage = 1, response = 1, guidance = true }),
	Veteran = table.freeze({ level = 3, damage = 1.35, response = 1.1, guidance = false }),
	Hardcore = table.freeze({ level = 4, damage = 1.65, response = 1.2, guidance = false }),
})

Catalog.Acts = table.freeze({ "Conflicting Orders", "The Cover-Up", "Hostile Orders" })

Catalog.Cinematic = table.freeze({
	skippable = true,
	subtitles = true,
	reducedMotion = true,
	openingShots = table.freeze({ "Establishing", "Dialogue", "FirstPersonHandoff" }),
	endingShots = table.freeze({ "Dialogue", "DebriefFade" }),
})

local missions = {
	{
		title = "Contract Day",
		operator = "Mason",
		setting = "Black Harbor",
		briefing = "A container vanished from Bay Four. Recover the original dispatch record before the terminal is wiped.",
		outcome = "The original dispatch survived. Command ordered Rookwell off the wharf before Vega reported what the team had found.",
		objectives = {
			{ "interact", "Check your kit at the dockside station" },
			{ "defend", "Start the backup at the freight terminal", nil, {
				station = "Freight terminal", action = "Start backup", support = "Vega",
				status = "Hold while Vega copies the log", seconds = 14, guards = 2,
			} },
			{ "collect", "Recover the original dispatch from the office" },
			{ "reach", "Meet Vega on the east wharf" },
		},
		evidence = { "Training checklist", "Shipment label", "Withdrawal order" },
		rewards = { "calling_card.contract_day" },
		opening = {
			{ "Vega", "Bay Four's empty. The manifest says it always was." },
			{ "Mason", "I signed that container in last night." },
			{ "Vega", "The terminal's being wiped. I need time to copy the log." },
			{ "Mason", "I'll cover you. Then we take the original." },
		},
		ending = {
			{ "Vega", "Command wants us off the wharf. Leave the records." },
			{ "Mason", "You told them what we found?" },
			{ "Vega", "I hadn't sent the report yet." },
			{ "Mason", "Then they already knew. Keep both copies." },
		},
	},
	{
		title = "Empty Streets",
		operator = "Mason",
		setting = "Downtown",
		briefing = "Find missing personnel in the evacuated district and bring them to the assembly point.",
		outcome = "The recovered message names Harrow. Its origin still needs verification.",
		objectives = {
			{ "reach", "Reach the assembly point" },
			{ "reach", "Locate the missing personnel" },
			{ "escort", "Assist the evacuation" },
			{ "interact", "Recover the dispatch terminal" },
		},
		evidence = { "Evacuation notice", "Personnel list", "Dispatch copy" },
		opening = {
			{ "Hale", "The district has been evacuated. Some of our people haven't checked in." },
			{ "Mason", "We'll get them to the assembly point." },
			{ "Vega", "A dispatch message just came through." },
		},
		ending = {
			{ "Vega", "The message identifies Harrow." },
			{ "Mason", "It identifies a name. That's not the same as proof." },
			{ "Hale", "Everyone we found is accounted for." },
			{ "Mason", "Good. Send the record." },
		},
	},
	{
		title = "Other Side",
		operator = "Sable",
		setting = "Desert compound",
		briefing = "Restore Harrow's local communications and retrieve the original order log.",
		outcome = "The authorization changed after Harrow arrived. Sable suspects someone outside the company.",
		objectives = {
			{ "interact", "Restore local communications" },
			{ "escort", "Assist departing personnel" },
			{ "collect", "Retrieve the order log" },
			{ "dialogue", "Return to Graves" },
		},
		evidence = { "Contract excerpt", "Relay log", "Signed order" },
		opening = {
			{ "Graves", "Communications are down. Finish the evacuation and report back." },
			{ "Sable", "Our dispatch log contradicts the contract." },
			{ "Graves", "Bring me the record when you're done." },
		},
		ending = {
			{ "Sable", "The authorization was changed after we arrived." },
			{ "Graves", "That isn't our signature." },
			{ "Sable", "Then somebody else is giving orders." },
		},
	},
	{
		title = "Broken Signal",
		operator = "Mason",
		setting = "Relay facility",
		briefing = "Bring the relay online and give Vega time to compare the recovered logs.",
		outcome = "Vega identified a single authorization signature on both companies' orders and preserved the comparison.",
		objectives = {
			{ "interact", "Activate the console" },
			{ "interact", "Restore the relay" },
			{ "defend", "Protect the team during the relay defense" },
			{ "interact", "Compare the recovered logs" },
		},
		evidence = { "Relay ticket", "Authorization hash", "Incident memo" },
		opening = {
			{ "Vega", "The relay is offline. We need the terminal working." },
			{ "Mason", "Tell me when you have a connection." },
			{ "Vega", "I'll compare the recovered logs." },
		},
		ending = {
			{ "Vega", "Same authorization signature, two different companies." },
			{ "Mason", "Somebody wanted us to blame each other." },
			{ "Vega", "I'll preserve the comparison." },
		},
	},
	{
		title = "Iron Ledger",
		operator = "Sable",
		setting = "Industrial offices",
		briefing = "Meet the witness and trace the archived payments connected to the incident.",
		outcome = "The ledger dates the payments before the incident and points to Director Vale.",
		objectives = {
			{ "collect", "Search the office records" },
			{ "reach", "Locate the witness" },
			{ "escort", "Escort the witness to safety" },
			{ "interact", "Review the financial archive" },
		},
		evidence = { "Invoice", "Payment ledger", "Witness note" },
		opening = {
			{ "Sable", "These records go back months." },
			{ "Flint", "The witness is waiting." },
			{ "Sable", "Let's hear what they have to say." },
		},
		ending = {
			{ "Witness", "The payments were approved before the incident." },
			{ "Sable", "Can you verify that?" },
			{ "Witness", "The ledger has everything." },
			{ "Sable", "We'll make sure it survives." },
		},
	},
	{
		title = "No Safe Contract",
		operator = "Mason",
		setting = "Mountain installation",
		briefing = "Rejoin Cross's isolated team and recover the incident report from the archive.",
		outcome = "The archived contract links the installation to a containment program omitted from the team's briefing.",
		objectives = {
			{ "reach", "Find the isolated team" },
			{ "interact", "Inspect the facility" },
			{ "collect", "Collect the incident report" },
			{ "reach", "Regroup with Cross and Vega" },
		},
		evidence = { "Personnel roster", "Incident summary", "Contract annex" },
		opening = {
			{ "Cross", "We lost contact with headquarters." },
			{ "Mason", "Are your people safe?" },
			{ "Cross", "They're waiting inside." },
			{ "Vega", "There's an incident report in the archive." },
		},
		ending = {
			{ "Vega", "This contract references a containment program." },
			{ "Mason", "Why was that omitted from our briefing?" },
			{ "Cross", "Nobody told us what we were guarding." },
		},
	},
	{
		title = "Ceasefire",
		operator = "Sable",
		setting = "Transit depot",
		briefing = "Meet Mason at the neutral depot to compare the two companies' records.",
		outcome = "Mason and Sable agreed to cooperate and share evidence after finding the same authorization again.",
		objectives = {
			{ "dialogue", "Meet Mason" },
			{ "interact", "Exchange records" },
			{ "interact", "Complete the joint interaction" },
			{ "reach", "Reach the departure point" },
		},
		evidence = { "Meeting note", "Shared log", "Ceasefire record" },
		opening = {
			{ "Sable", "I brought the records." },
			{ "Mason", "So did I." },
			{ "Sable", "We can compare them without another fight." },
			{ "Mason", "Agreed." },
		},
		ending = {
			{ "Mason", "The same signature appears again." },
			{ "Sable", "Then the rivalry was useful to someone." },
			{ "Mason", "We share everything from here." },
			{ "Sable", "Until the truth is out." },
		},
	},
	{
		title = "Missing Witness",
		operator = "Mason",
		setting = "Research administration",
		briefing = "Find Dr. Ellis Mercer, help them leave the site, and preserve the incident records.",
		outcome = "Mercer documented the cover-up and warned that other quarantine sites were losing contact.",
		objectives = {
			{ "dialogue", "Locate Mercer" },
			{ "escort", "Assist the evacuation" },
			{ "collect", "Retrieve the incident records" },
			{ "dialogue", "Debrief with Mercer" },
		},
		evidence = { "Witness statement", "Incident chronology", "Quarantine notice" },
		opening = {
			{ "Mercer", "I thought nobody was coming." },
			{ "Mason", "We're here to help you leave." },
			{ "Mercer", "The incident records are still in the archive." },
		},
		ending = {
			{ "Mercer", "They hid the failures." },
			{ "Vega", "We have the records." },
			{ "Mercer", "There are other quarantine sites. They're losing contact." },
			{ "Mason", "We'll pass on the warning." },
		},
	},
	{
		title = "Paper Trail",
		operator = "Sable",
		setting = "Records center",
		briefing = "Make verified copies of the three authorization records before the archive is withdrawn.",
		outcome = "Nyx verified the archive and traced the withdrawal request to Vale's office.",
		objectives = {
			{ "collect", "Collect three authorization records", { "authorization-a", "authorization-b", "authorization-c" } },
			{ "interact", "Verify the records at the terminal" },
			{ "interact", "Preserve the archive" },
			{ "reach", "Exit the records center" },
		},
		evidence = { "Authorization A", "Authorization B", "Authorization C" },
		opening = {
			{ "Nyx", "Three authorization records remain accessible." },
			{ "Sable", "We need verified copies." },
			{ "Nyx", "The archive is scheduled to close." },
		},
		ending = {
			{ "Nyx", "Verification complete." },
			{ "Sable", "Preserve the copy." },
			{ "Nyx", "Vale's office issued the withdrawal request." },
			{ "Sable", "That belongs in the evidence too." },
		},
	},
	{
		title = "Last Broadcast",
		operator = "Mason",
		setting = "Coastal relay",
		briefing = "Bring the coastal relay online and transmit the verified evidence.",
		outcome = "Independent authorities and the public archive acknowledged receipt of the evidence.",
		objectives = {
			{ "interact", "Restore the console" },
			{ "interact", "Complete the evidence transmission" },
			{ "interact", "Confirm receipt" },
			{ "reach", "Regroup with the team" },
		},
		evidence = { "Relay status", "Evidence index", "Receipt" },
		opening = {
			{ "Vega", "The relay can transmit the archive." },
			{ "Mason", "Is the evidence ready?" },
			{ "Vega", "Every verified record is indexed." },
		},
		ending = {
			{ "Vega", "Receipt confirmed." },
			{ "Mason", "Who has it?" },
			{ "Vega", "Independent authorities and the public archive." },
			{ "Mason", "Then they can't erase it quietly." },
		},
	},
	{
		title = "Chain of Command",
		operator = "Sable",
		setting = "Operations campus",
		briefing = "Find the remaining witnesses, secure the authorization archive, and ask Graves to testify.",
		outcome = "Graves agreed to testify. The testimony and archive confirm Vale's location.",
		objectives = {
			{ "reach", "Locate the witnesses" },
			{ "collect", "Recover the archive" },
			{ "dialogue", "Speak with Graves" },
			{ "escort", "Leave together" },
		},
		evidence = { "Witness list", "Final archive", "Testimony note" },
		opening = {
			{ "Sable", "Graves, we need your testimony." },
			{ "Graves", "I followed the contract." },
			{ "Sable", "The records show who changed it." },
		},
		ending = {
			{ "Graves", "I should have questioned the order." },
			{ "Sable", "You can still tell the truth." },
			{ "Graves", "I'll testify." },
			{ "Sable", "Then come with us." },
		},
	},
	{
		title = "Hostile Orders",
		operator = "Mason",
		setting = "Executive facility",
		briefing = "Help the witnesses leave the executive facility and verify the final evidence archive.",
		outcome = "Fictional authorities detained Vale and confirmed custody of the evidence. A new report arrived from Quarantine Zero.",
		objectives = {
			{ "escort", "Assist the rescue" },
			{ "collect", "Secure the evidence" },
			{ "survive", "Complete the final encounter" },
			{ "ending", "Detention and epilogue" },
		},
		evidence = { "Executive memo", "Evidence receipt", "Emergency report" },
		rewards = { "emblem.hostile_orders_completion", "cosmetic.hostile_orders_completion" },
		opening = {
			{ "Mason", "The witnesses come first." },
			{ "Vega", "The final archive is ready for verification." },
			{ "Sable", "I'll meet you at the debrief." },
		},
		ending = {
			{ "Vale", "You were paid to follow orders." },
			{ "Mason", "Not to erase the truth." },
			{ "Sable", "The evidence is public." },
			{ "Vega", "Authorities have confirmed custody." },
			{ "Vega", "Emergency report from Quarantine Zero. We have another problem.", "Epilogue" },
		},
	},
}

local function dialogueLines(lines)
	local result = {}
	for index, line in lines do
		result[index] = table.freeze({ speaker = line[1], text = line[2], scene = line[3] })
	end
	return table.freeze(result)
end

for number, definition in missions do
	local missionId = "M" .. number
	local checkpoints = {}
	for completed = 0, #definition.objectives do
		checkpoints[completed + 1] = ("%s-%02d"):format(missionId, completed)
	end

	local objectives = {}
	for index, beat in definition.objectives do
		objectives[index] = table.freeze({
			id = ("%s-O%d"):format(missionId, index),
			kind = beat[1],
			prompt = beat[2],
			interactions = if beat[3] then table.freeze(beat[3]) else nil,
			encounter = if beat[4] then table.freeze(beat[4]) else nil,
		})
	end

	local evidence = {}
	for index, title in definition.evidence do
		evidence[index] = table.freeze({ id = ("%s-E%d"):format(missionId, index), title = title })
	end

	definition.id = missionId
	definition.number = number
	definition.act = Catalog.Acts[math.ceil(number / 4)]
	definition.faction = if definition.operator == "Mason" then "Rookwell" else "Harrow"
	definition.checkpoints = table.freeze(checkpoints)
	definition.objectives = table.freeze(objectives)
	definition.evidence = table.freeze(evidence)
	definition.rewards = table.freeze(definition.rewards or {})
	definition.opening = dialogueLines(definition.opening)
	definition.ending = dialogueLines(definition.ending)
	table.freeze(definition)
end

Catalog.Missions = table.freeze(missions)
return table.freeze(Catalog)
