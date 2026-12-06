const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

async function main() {
  const db = new PGlite();
  try {
    await db.exec(`
      CREATE SCHEMA fantasy;
      CREATE TABLE fantasy.race (race_id integer PRIMARY KEY, race text);
      CREATE TABLE fantasy.users (
        id integer PRIMARY KEY,
        race_id integer REFERENCES fantasy.race,
        payer integer NOT NULL CHECK (payer IN (0, 1))
      );
      CREATE TABLE fantasy.items (item_code text PRIMARY KEY, game_items text);
      CREATE TABLE fantasy.events (
        transaction_id integer PRIMARY KEY,
        id integer REFERENCES fantasy.users,
        item_code text REFERENCES fantasy.items,
        amount numeric
      );
      INSERT INTO fantasy.race VALUES (1, 'Human'), (2, 'Northman'), (3, 'Demon');
      INSERT INTO fantasy.users VALUES
        (1, 1, 1), (2, 1, 0), (3, 1, 1), (4, 2, 1), (5, 3, 0), (6, 2, 0);
      INSERT INTO fantasy.items VALUES ('A', 'Item A'), ('B', 'Item B'), ('C', 'Item C');
      INSERT INTO fantasy.events VALUES
        (1, 1, 'A', 10), (2, 1, 'A', 20), (3, 1, 'A', 30), (4, 1, 'A', 50),
        (5, 1, 'B', 40), (6, 2, 'B', 100), (7, 4, 'B', 200), (8, 5, 'C', 0);
    `);
    const sql = fs.readFileSync(path.join(__dirname, '../sql/analysis.sql'), 'utf8');
    const results = await db.exec(sql);
    assert.equal(results.length, 6);
    const [players, races, stats, zero, items, activity] = results.map(r => r.rows);
    assert.equal(Number(players[0].registered_players), 6);
    assert.equal(Number(players[0].paying_players), 3);
    assert.equal(Number(players[0].paying_players_share), 0.5);
    assert.equal(Number(races.find(r => r.race === 'Human').paying_players_share), 0.6667);
    assert.equal(Number(races.find(r => r.race === 'Demon').paying_players), 0);
    assert.equal(Number(stats[0].purchases), 8);
    assert.equal(Number(stats[0].total_amount), 450);
    assert.equal(Number(stats[0].min_amount), 0);
    assert.equal(Number(stats[0].max_amount), 200);
    assert.equal(Number(stats[0].avg_amount), 56.25);
    assert.equal(Number(stats[0].median_amount), 30);
    assert.ok(Number(stats[0].stddev_amount) > 0);
    assert.equal(Number(zero[0].zero_amount_purchases), 1);
    assert.equal(Number(zero[0].zero_amount_share), 0.125);
    assert.equal(items[0].item_code, 'B'); // A has more sales; B has more buyers.
    assert.equal(Number(items[0].sales_count), 3);
    assert.equal(Number(items[0].buyers_count), 3);
    assert.equal(Number(items[0].buyers_share), 1);
    assert.equal(Number(items.find(r => r.item_code === 'A').sales_share), 0.5714);
    assert.equal(Number(items.find(r => r.item_code === 'C').sales_count), 0);
    const human = activity.find(r => r.race === 'Human');
    assert.equal(Number(human.buyers), 2);
    assert.equal(Number(human.buyers_share), 0.6667);
    assert.equal(Number(human.paying_buyers_share), 0.5);
    assert.equal(Number(human.purchases_per_buyer), 3);
    assert.equal(Number(human.avg_purchase_amount_per_buyer), 65);
    assert.equal(Number(human.weighted_avg_purchase_amount), 41.67);
    assert.equal(Number(human.total_amount_per_buyer), 125);
    const demon = activity.find(r => r.race === 'Demon');
    assert.equal(Number(demon.buyers), 0);
    assert.equal(Number(demon.buyers_share), 0);
    assert.equal(demon.paying_buyers_share, null);
    assert.equal(demon.purchases_per_buyer, null);

    await db.exec('TRUNCATE fantasy.events, fantasy.users;');
    const empty = (await db.exec(sql)).map(r => r.rows);
    assert.equal(Number(empty[0][0].registered_players), 0);
    assert.equal(empty[0][0].paying_players_share, null);
    assert.equal(empty[1].length, 0);
    assert.equal(empty[2][0].avg_amount, null);
    assert.equal(empty[3][0].zero_amount_share, null);
    assert.ok(empty[4].every(r => Number(r.sales_count) === 0 && r.sales_share === null));
    assert.equal(empty[5].length, 0);
    console.log('PASS: all 6 queries; buyer weighting, item ranking, zero transactions, empty groups and empty tables.');
  } finally {
    await db.close();
  }
}
main().catch(error => { console.error(error); process.exitCode = 1; });
