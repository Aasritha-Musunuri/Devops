using System.Net;
using System.Net.Http.Json;
using Microsoft.AspNetCore.Mvc.Testing;
using Shipping.Web;
using Xunit;

namespace Shipping.Tests;

public class CalculatorTests
{
    [Theory]
    [InlineData(499, 50)]
    [InlineData(500, 0)]
    [InlineData(750, 0)]
    [InlineData(0, 50)]
    public void CalculatesShipping(int amount, int expected) =>
        Assert.Equal(expected, ShippingCalculator.ShippingCharge(amount));

    [Fact]
    public void RejectsNegativeAmount() =>
        Assert.Throws<ArgumentOutOfRangeException>(() => ShippingCalculator.ShippingCharge(-1));
}

public class WebsiteTests : IClassFixture<WebApplicationFactory<Program>>
{
    private readonly HttpClient client;

    public WebsiteTests(WebApplicationFactory<Program> factory) =>
        client = factory.CreateClient();

    [Fact]
    public async Task ServesThePage()
    {
        var response = await client.GetAsync("/");
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Contains("id=\"quote-form\"", await response.Content.ReadAsStringAsync());
    }

    [Fact]
    public async Task ReportsHealth()
    {
        var health = await client.GetFromJsonAsync<Health>("/health");
        Assert.Equal("ok", health!.Status);
    }

    [Fact]
    public async Task ReturnsShippingAndTotal()
    {
        var below = await client.GetFromJsonAsync<Quote>("/api/shipping?amount=499");
        Assert.Equal(new Quote(499, 50, 549), below);
        var threshold = await client.GetFromJsonAsync<Quote>("/api/shipping?amount=500");
        Assert.Equal(new Quote(500, 0, 500), threshold);
        var largest = await client.GetFromJsonAsync<Quote>("/api/shipping?amount=2147483647");
        Assert.Equal(new Quote(int.MaxValue, 0, int.MaxValue), largest);
    }

    [Fact]
    public async Task RejectsInvalidInput()
    {
        foreach (var query in new[] { "", "?amount=-1", "?amount=1.5", "?amount=abc",
            "?amount=2147483648", "?amount=1&amount=2" })
            Assert.Equal(HttpStatusCode.BadRequest, (await client.GetAsync("/api/shipping" + query)).StatusCode);
    }

    [Fact]
    public async Task ReturnsNotFoundForUnknownPath() =>
        Assert.Equal(HttpStatusCode.NotFound, (await client.GetAsync("/missing")).StatusCode);

    [Fact]
    public async Task RejectsPostRequests() =>
        Assert.Equal(HttpStatusCode.MethodNotAllowed,
            (await client.PostAsync("/api/shipping", null)).StatusCode);

    private record Health(string Status);
    private record Quote(int Amount, int Shipping, long Total);
}
