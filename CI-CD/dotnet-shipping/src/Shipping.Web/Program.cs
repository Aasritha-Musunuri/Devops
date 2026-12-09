using System.Globalization;
using Shipping.Web;

var builder = WebApplication.CreateBuilder(args);
var app = builder.Build();

app.UseDefaultFiles();
app.UseStaticFiles();

app.MapGet("/health", () => Results.Ok(new { status = "ok" }));

app.MapGet("/api/shipping", (HttpRequest request) =>
{
    var values = request.Query["amount"];
    if (request.Query.Count != 1 || values.Count != 1)
        return Results.BadRequest(new { error = "Enter one order amount." });

    var text = values[0];
    if (string.IsNullOrEmpty(text) || text.Any(c => c < '0' || c > '9') ||
        !int.TryParse(text, NumberStyles.None, CultureInfo.InvariantCulture, out var amount))
        return Results.BadRequest(new { error = "Enter a whole number from 0 to 2147483647." });

    var shipping = ShippingCalculator.ShippingCharge(amount);
    return Results.Ok(new { amount, shipping, total = (long)amount + shipping });
});

app.Run();

public partial class Program { }
