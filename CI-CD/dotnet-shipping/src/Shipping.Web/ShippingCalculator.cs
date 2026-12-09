namespace Shipping.Web;

public static class ShippingCalculator
{
    public static int ShippingCharge(int amount)
    {
        if (amount < 0)
            throw new ArgumentOutOfRangeException(nameof(amount), "Amount cannot be negative.");

        return amount >= 500 ? 0 : 50;
    }
}
