# Public board: the rules

First draft, 2026-11-30. **Picked** means the owner chose it. **Draft** means the owner's first draft, to be talked
through with Daniel. Nothing here is built yet. The numbers in brackets are the choices in #15.

The design document has the reasoning, the mockups and the history:
https://claude.ai/artifact/5N16NQfJMzpfFwP98Gy4n6. The work is tracked in #13. To change a rule, open a pull request
to this file.

## 1. What goes public

1.1 One switch, off by default, turns on the whole public board: kill orders and the leaderboard. **Picked**
1.2 Every public setting sits on a Public page in Settings, beside Sharing. Quick setup has one line, "Public board:
    Off", that opens it. **Picked**
1.3 With the switch on, you are on the public leaderboard. Mode Private and "What you share: Nothing" keep you off
    everything public. **Picked**
1.4 Only four things go on the public channel:
    - an order;
    - a pledge of gold;
    - a claim or a witness;
    - your own score this week.
1.5 Never public:
    - kills, deaths and assists one by one;
    - rank-ups, streaks, sprees and revenge;
    - letters and News;
    - the guild's leaderboard and all-time scores;
    - Versus and the Death Note;
    - Karma (Shame and Kudos);
    - sightings and zones;
    - helpers and payments;
    - automatic orders from a death, and guild orders.
1.6 Nothing public pops up. A stranger's order or row never brings a letter, toast, sound or chat line. Only those
    who put gold on an order get a card, and only about the claim on it.
1.7 Grudgekeeper never moves gold by itself.

## 2. Posting a kill order

2.1 The poster offers Guild or Public, but only while the switch is on. Guild is chosen every time. An order is one
    or the other, never both. (3) **Picked**
2.2 Public is only for someone who killed you, or someone in your guild, in the last 7 days, as your own client saw
    it. For anyone else Public is greyed, with the reason shown. (2) **Picked**
2.3 Never on a guildie, a friend, yourself, or anyone seen on your own side.
2.4 Gold: at most 50g from the poster and 10g from each backer, with at most 10 backers. A pot is at most 150g.
    (4) **Picked**
2.5 A public order lasts 48 hours. It has no free-text note, only one of three whys: Camping, Ganking or Killed me.
2.6 At most 3 open public orders per poster, 5 new ones a day per poster, and 3 posters on one target.
2.7 After a claimed kill, nobody can post the same target for 24 hours.
2.8 To add gold to an order that is already up, the order's side decides. Post a kill order lists the open orders
    first (#31).

## 3. Claims, and what closes an order

3.1 A client claims only from its own killing blow (PARTY_KILL naming it or its pet) with an honour award beside it.
    There is no button to claim by hand.
3.2 There is no Confirm button. The poster's client checks a claim's proof against the target's GUID, and the order
    closes on the earliest right claim. Until then, claims keep coming. (13) **Draft**
3.3 Witnesses are other Grudgekeepers near the death, outside the claimer's group and guild, who say they saw it.
    They count only when heard within 15 s of the claim, and at most 3 per order.
    Every order carries a seal, and every claim and witness carries a proof. Both are hashes that only someone who has
    had the target on screen can make. (12) **Draft**
3.4 One hunter makes at most 3 claims an hour and 10 a day.
3.5 One kill takes an order off the board. The board never pays twice for killing the same player at their corpse.
3.6 A claimer more than 10 levels under the target is shown in red. Witnesses that far under don't count. The level
    counts as your own client sees it, and against the level history (5.3). (14) **Draft**; open: the 10.

## 4. Paying

4.1 Each payer decides alone, on the evidence their own client has. (8) **Draft**
4.2 After a claim, the mailbox card fills in the letter, and you press Send. (5) **Picked**
4.3 Money that reaches the hunter by mail or in a trade marks the share as paid by itself.
4.4 A bounty owed for 3 days with no word of paying stops your new orders until it is paid. This is built for the
    guild (#18), and applies on public too. (11) **Picked**
4.5 On public, a payer may answer "not convinced". That is kept as a dispute, and never locks anyone. (11) **Picked**
4.6 Disputes are kept only in your own saved file, about 200 of them for 30 days, and never sent.

## 5. Trust: what a receiver believes

5.1 Every message is about the sender's own things, and nothing is relayed. The server's sender name is the only
    identity.
5.2 Every message carries a checksum: a speed bump against copying a message and editing it, not a secret.
    (6) **Picked**
5.3 Every message carries the sender's own level. Any of these is a lie:
    - the level goes down;
    - it rises faster than anyone levels in the time since the sender was last heard;
    - it is more than one level away from what your own client sees on that player.
    The owner's idea, 2026-11-30; open: the rate. **Draft**
5.4 A lie no honest client can make hides the sender: a wrong seal or proof, or a broken level or score bound. A
    guildie's client that catches one hides the sender for the whole guild, at most 5 a day from one guildie. The
    hiding rests on a GUID that stays the same, check (h).
5.5 Hide this player drops everything from that player before it is read. It holds up to 200 names.
5.6 Trust you earn is never sent. Your client remembers players whose claims matched what you or your guild saw:
    200 names, for 30 days.

## 6. The public leaderboard

6.1 It is weekly only, on the game's weekly reset. There is no all-time public board. (15) **Picked**
6.2 It shows each opted-in player's own points, kills, assists and deaths this week, ranked by points, under the line
    "For fun: every number here is the player's own word".
6.3 No victims, zones, guilds or gold go on it.
6.4 It is held to the guild's bounds: at most 9 points a kill and 5 an assist. Week numbers only grow, and at most a
    set amount an hour (open: the amount). A row that breaks a bound is hidden.
6.5 A row is sent when it changes: at most every 15 minutes while it could make the top 100, otherwise hourly. A
    client keeps the top 100, its own row, and the rows it hides.
6.6 Seen kills, confirmed by witnesses (3.3), can come later as a column.

## 7. Where it shows

7.1 Kill orders: Guild · Public · Mine · Done. Mine holds your orders from both sides. (1) **Picked**
7.2 Leaderboard, the guild tab from #16: This week · All time · Public · News. Public shows this week only.
    (9, 15) **Picked**
7.3 Public shows only while the switch is on.
7.4 While the switch is on, every page's title says who sees it: GUILD ONLY, PUBLIC, or ONLY YOU (the Death Note). Mine
    tags its public rows. **Picked**
7.5 The near warning: the guild's row stays on Warnings, and the public row goes on the Public page, off by default.
    (10) **Draft**

## 8. The channel, and sending

8.1 A custom channel per side, GKBounty (spares: GKBounty2, GKBounty3), with the prefix GKBoard. The game's own
    channels carry no addon messages (check (f), 2026-11-30).
8.2 If the channel gets locked, the client moves to the next name and says so once on the Public tab. We never set a
    password.
8.3 One message at a time, at least 2 seconds apart. On a throttle answer (3 or 8), wait and try again.
8.4 A message is never split. The longest, an order, is 128 of the 255 bytes allowed.
8.5 What a client reads: at most 10 messages a minute and 60 an hour from one sender, 120 a minute in all, and 20
    new posters an hour. Its own orders are said again every 15 minutes (plus or minus 3), and 60 s after joining.
    There is no ask-and-answer.
8.6 A message from the other side turns the board off, and says so once.

## Still to learn in the game, before any code (#14)

- (a) Can a channel's owner lock others out?
- (c) Does a channel reach guildies on other internal realms?
- (e) Does a hidden channel show in chat?
- (g) Can a client read another player's honour? This only matters for witnesses.
- (h) Does a GUID stay the same? The seal and the hiding rest on it.
- (j) The throttle's numbers.

Answered so far: (b) no, one channel per side under one name (2026-11-30); (d) at least 18 channels; (f) as in
8.1; (i) the /who is dropped.
