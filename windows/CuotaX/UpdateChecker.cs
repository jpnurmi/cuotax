// SPDX-License-Identifier: MIT

using System.Reflection;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace CuotaX;

internal sealed class UpdateChecker : IDisposable
{
    private const string ApiUrl = "https://api.github.com/repos/jpnurmi/cuotax";

    private readonly HttpClient _client;
    private readonly string? _buildCommit;

    internal UpdateChecker(HttpClient? client = null, string? buildCommit = null)
    {
        _client = client ?? new HttpClient { Timeout = TimeSpan.FromSeconds(15) };
        _buildCommit = buildCommit ?? Assembly.GetExecutingAssembly()
            .GetCustomAttributes<AssemblyMetadataAttribute>()
            .FirstOrDefault(attribute => attribute.Key == "BuildCommit")
            ?.Value;
    }

    internal async Task<string?> AvailableUpdateAsync(CancellationToken cancellationToken = default)
    {
        if (!IsCommit(_buildCommit))
        {
            return null;
        }

        using var releaseRequest = CreateRequest($"{ApiUrl}/releases/latest");
        using var releaseResponse = await _client.SendAsync(releaseRequest, cancellationToken);
        if (!releaseResponse.IsSuccessStatusCode)
        {
            return null;
        }

        var tag = LatestReleaseTag(
            await releaseResponse.Content.ReadAsStringAsync(cancellationToken)
        );
        if (tag is null)
        {
            return null;
        }

        using var compareRequest = CreateRequest(
            $"{ApiUrl}/compare/{_buildCommit}...{Uri.EscapeDataString(tag)}"
        );
        using var compareResponse = await _client.SendAsync(compareRequest, cancellationToken);
        if (!compareResponse.IsSuccessStatusCode)
        {
            return null;
        }

        return HasUpdate(await compareResponse.Content.ReadAsStringAsync(cancellationToken))
            ? tag
            : null;
    }

    internal static string? LatestReleaseTag(string json)
    {
        try
        {
            var tag = JsonSerializer.Deserialize<Release>(json)?.TagName;
            return string.IsNullOrEmpty(tag) ? null : tag;
        }
        catch (JsonException)
        {
            return null;
        }
    }

    internal static bool HasUpdate(string json)
    {
        try
        {
            var comparison = JsonSerializer.Deserialize<Comparison>(json);
            return comparison is { Status: "ahead", AheadBy: > 0 };
        }
        catch (JsonException)
        {
            return false;
        }
    }

    public void Dispose() => _client.Dispose();

    private static HttpRequestMessage CreateRequest(string url)
    {
        var request = new HttpRequestMessage(HttpMethod.Get, url);
        request.Headers.Add("Accept", "application/vnd.github+json");
        request.Headers.Add("User-Agent", "CuotaX");
        return request;
    }

    private static bool IsCommit(string? value) =>
        value is { Length: 40 }
        && value.All(character => character is >= '0' and <= '9' or >= 'a' and <= 'f');

    private sealed record Release([property: JsonPropertyName("tag_name")] string? TagName);

    private sealed record Comparison(
        [property: JsonPropertyName("status")] string? Status,
        [property: JsonPropertyName("ahead_by")] int AheadBy
    );
}
