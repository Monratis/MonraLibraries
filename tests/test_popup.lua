-- Our own question boxes: they build, show, answer and close without the game's StaticPopup.
local function widget()
    local w = { shown = false, scripts = {} }
    function w:SetScript(name, fn) self.scripts[name] = fn end
    function w:Show() self.shown = true end
    function w:Hide()
        if not self.shown then return end
        self.shown = false
        if self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    function w:IsShown() return self.shown end
    function w:SetShown(on) if on then self:Show() else self:Hide() end end
    function w:SetText(t) self.value = t end
    function w:GetText() return self.value end
    function w:GetHeight() return 120 end
    function w:GetStringHeight() return 14 end
    function w:CreateFontString() return widget() end
    function w:Click() self.scripts.OnClick(self) end
    return setmetatable(w, { __index = function() return function() end end })
end
UIParent, UISpecialFrames, tinsert = widget(), {}, table.insert
CreateFrame = function() return widget() end
dofile("Libs/MonraPopup.lua")

local got
MonraPopup.Dialogs.ASK = { text = "Delete %s?", button1 = "Yes", button2 = "No",
    OnAccept = function(_, data) got = data end, OnCancel = function() got = "cancelled" end }
MonraPopup.Dialogs.NAME = { text = "Name:", button1 = "OK", button2 = "No", hasEditBox = true,
    OnAccept = function(self) got = self:GetEditBox():GetText() end }

local box = MonraPopup.Show("ASK", "macro", nil, 7)
assert(box and box.shown and box.text.value == "Delete macro?", "the question shows with its argument")
box.button1:Click()
assert(got == 7 and not box.shown, "accept hands over the data and closes")
box = MonraPopup.Show("ASK", "macro")
box.data = 9 -- as callers of StaticPopup_Show do
box.button1:Click()
assert(got == 9, "data set after Show reaches OnAccept")
MonraPopup.Show("ASK", "x").button2:Click()
assert(got == "cancelled", "the second button cancels")
local name = MonraPopup.Show("NAME")
name.editBox:SetText("Set one")
name.editBox.scripts.OnEnterPressed(name.editBox)
assert(got == "Set one" and not name.shown, "Enter accepts the typed text")
MonraPopup.Dialogs.CHAIN = { text = "%s", button1 = "Yes", button2 = "No",
    OnAccept = function(self) if self.data == 1 then MonraPopup.Show("CHAIN", "again", nil, 2) end end }
local chain = MonraPopup.Show("CHAIN", "first", nil, 1)
chain.button1:Click()
assert(chain.shown and chain.data == 2, "a question asked from an answer stays up")
chain.button1:Click()
assert(not chain.shown, "and closes when answered")
assert(MonraPopup.Show("NOPE") == nil, "an unknown key shows nothing")
assert(#UISpecialFrames == 0, "Esc must not close other windows with a box")
local q = MonraPopup.Show("ASK", "x")
got = nil
q.scripts.OnKeyDown(q, "W")
assert(q.shown and got == nil, "other keys leave the box alone")
q.scripts.OnKeyDown(q, "ESCAPE")
assert(not q.shown and got == "cancelled", "Esc answers as the second button")
local a, b = MonraPopup.Show("ASK", "a"), MonraPopup.Show("NAME")
MonraPopup.Hide("ASK")
MonraPopup.Show("ASK", "a")
assert(a.top ~= b.top, "a box shown again does not land on another")
MonraPopup.Hide("ASK")
MonraPopup.Hide("NAME")
assert(not MonraPopup.Asking(), "nothing on screen: the pad is not asked for")
MonraPopup.Show("ASK", "x")
assert(MonraPopup.Asking(), "a question on screen has the pad")
MonraPopup.Hide("ASK")
MonraPopup.Dialogs.BY_ITSELF = { text = "Invite", button1 = "OK", unprompted = true }
MonraPopup.Show("BY_ITSELF")
assert(not MonraPopup.Asking(), "a box that came up by itself takes nothing")
print("OK test_popup.lua")
