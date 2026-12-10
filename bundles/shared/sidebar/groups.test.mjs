// node --test bundles/shared/sidebar/groups.test.mjs
import test from "node:test";
import assert from "node:assert/strict";
import {
  GROUP_LABEL, arrange, cleanName, colorIndex, groupName, groupable, labelArg, rowMenu,
} from "./sheet-side-custom/groups.js";

const item = (address, group = null) => ({ address, group });
const of = it => it.group;
const addresses = list => list.map(it => it.address);

test("groups come first, in the order of their first member; members keep tab order", () => {
  const items = [item("t1"), item("t2", "B"), item("t3", "A"), item("t4", "B"), item("t5"), item("t6", "A")];
  const { groups, loose } = arrange(items, of);
  assert.deepEqual(groups.map(g => g.name), ["B", "A"]);
  assert.deepEqual(addresses(groups[0].members), ["t2", "t4"]);
  assert.deepEqual(addresses(groups[1].members), ["t3", "t6"]);
  assert.deepEqual(addresses(loose), ["t1", "t5"]);
});

test("a space with no group has every row loose, in order", () => {
  const { groups, loose } = arrange([item("t1"), item("t2")], of);
  assert.deepEqual(groups, []);
  assert.deepEqual(addresses(loose), ["t1", "t2"]);
});

test("a group name is the label's value; a missing or empty label is no group", () => {
  assert.equal(groupName({ labels: { [GROUP_LABEL]: "본인인증 후속" } }), "본인인증 후속");
  assert.equal(groupName({ labels: { [GROUP_LABEL]: "" } }), null);
  assert.equal(groupName({ labels: {} }), null);
  assert.equal(groupName({}), null);
});

test("a terminal with a live parent cannot be grouped; one whose parent ended can", () => {
  const live = new Set(["t1"]);
  assert.equal(groupable({ address: "t9", parent: null }, live), true);
  assert.equal(groupable({ address: "t9", parent: "t1" }, live), false);
  assert.equal(groupable({ address: "t9", parent: "t2" }, live), true);
});

test("a typed name is trimmed; a blank one is no name", () => {
  assert.equal(cleanName("  의존성 크기 "), "의존성 크기");
  assert.equal(cleanName("   "), null);
  assert.equal(cleanName(""), null);
});

test("the label argument sets a name, or removes the label for none", () => {
  assert.equal(labelArg("A b"), `${GROUP_LABEL}=A b`);
  assert.equal(labelArg(null), `${GROUP_LABEL}=`);
});

test("a name always gets the same color slot, within range", () => {
  for (const name of ["A", "본인인증 후속", "npm 취약점 후속", ""]) {
    const i = colorIndex(name, 6);
    assert.ok(Number.isInteger(i) && i >= 0 && i < 6, `${name}: ${i}`);
    assert.equal(colorIndex(name, 6), i);
  }
  assert.notEqual(colorIndex("A", 6), colorIndex("B", 6));
});

test("a row's menu offers the space's other groups, a new group, and removal only when grouped", () => {
  assert.deepEqual(rowMenu("B", ["A", "B", "C"]), [
    { kind: "move", name: "A" }, { kind: "move", name: "C" }, { kind: "new" }, { kind: "remove" },
  ]);
  assert.deepEqual(rowMenu(null, ["A"]), [{ kind: "move", name: "A" }, { kind: "new" }]);
  assert.deepEqual(rowMenu(null, []), [{ kind: "new" }]);
});
