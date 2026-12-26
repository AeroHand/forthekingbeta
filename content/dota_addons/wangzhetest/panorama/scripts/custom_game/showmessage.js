"use strict";

(function () {
	var notice = $("#Notice");
	var label = $("#Message");
	var timeout;
	var last = -1;
	var previous;

	function dismiss() {
		timeout = undefined;
		notice.RemoveClass("Show");
	}

	var bindings = GameUI.CustomUIConfig().BindHud($.GetContextPanel(), function () {
		if (timeout !== undefined) $.CancelScheduled(timeout);
		notice.RemoveClass("Show");
	});
	bindings.event("showmessage", function (data) {
		var now = Game.GetGameTime();
		var message = data.Message;
		// Sound-only purchase acknowledgements must not clear a visible notice.
		if (message) {
			if (message === previous && now - last < 0.25 && timeout !== undefined) return;
			previous = message;
			last = now;
			label.text = $.Localize(message);
			notice.SetHasClass("Error", data.SoundName === "General.NoGold");
			notice.SetHasClass("Success", data.SoundName === "General.Buy");
			notice.AddClass("Show");
			if (timeout !== undefined) $.CancelScheduled(timeout);
			timeout = $.Schedule(1.65, dismiss);
		}
		if (data.SoundName) Game.EmitSound(data.SoundName);
	});
})();
