# CDNsun CDN API client for PowerShell

A PowerShell client for the CDNsun CDN API.

## Requirements

PowerShell 7.6 or later.

## Installation

Clone this repository next to your application directory. Place the `using module` statement shown below at the top of your script.

## Authentication

Set `CDNSUN_USERNAME` and `CDNSUN_PASSWORD` to your [CDN API credentials](https://cdnsun.com/knowledgebase/api/creating-and-accessing-a-cdn-api), not your dashboard login.

## Usage

Call `Get`, `Post`, `Put` or `Delete` with a relative path and optional data. Pass query parameters as a hashtable for `Get`. The other methods send the data as JSON. Each call returns the complete decoded JSON response.

### Get CDN service reports

```powershell
using module ../cdn-api-client-powershell/CDNsun.psd1

$client = [CdnApiClient]::new($env:CDNSUN_USERNAME, $env:CDNSUN_PASSWORD)
$report = $client.Get('cdns/123/reports', @{
    type = 'GB'
    period = '24h'
})
$report
```

Replace `123` with your CDN service ID.

### Purge CDN service content

Use the same client to remove files from the CDN cache:

```powershell
$response = $client.Post('cdns/123/purge', @{
    purge_paths = @('/images/image1.jpg', '/images/image2.jpg')
})
```

## Error handling

The client throws an exception if the request fails. API errors include the error message, HTTP status code and JSON response body, if available.

```powershell
try {
    $client.Get('cdns/123')
} catch [CdnApiException] {
    $errorResponse = $_.Exception
    [Console]::Error.WriteLine("HTTP $($errorResponse.StatusCode): $($errorResponse.Message)")
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
}
```

## API documentation

[CDNsun CDN API documentation](https://cdnsun.com/knowledgebase/api/documentation)
