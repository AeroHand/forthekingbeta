(function()
{
	var max = 12;
	$("#Tip").text = $.Localize("#tip_"+Math.round(Math.random()*(max-1)+1));
})();
