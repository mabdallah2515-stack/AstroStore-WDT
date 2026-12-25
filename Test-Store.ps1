$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$project = Join-Path $PSScriptRoot 'online_store'
$db = 'wdt_astrostore_smoke_' + [Guid]::NewGuid().ToString('N').Substring(0,8)
$server = if ($env:ASTROSTORE_TEST_SQL_SERVER) { $env:ASTROSTORE_TEST_SQL_SERVER } else { '.\SQLEXPRESS' }
$connection = "Server=$server;Database=$db;Trusted_Connection=True;TrustServerCertificate=True"
$base = 'http://localhost:5394'
$log = Join-Path $PSScriptRoot 'test-results'
New-Item -ItemType Directory -Force $log | Out-Null
$proc = $null
$checks = 0
function Assert-True($condition, [string]$label) {
    if (-not $condition) { throw "FAIL: $label" }
    $script:checks++
    Write-Host "PASS: $label" -ForegroundColor Green
}
function Get-Page([string]$path, $session) {
    (Invoke-WebRequest -UseBasicParsing -Uri "$base$path" -WebSession $session -TimeoutSec 20).Content
}
function Field([string]$html,[string]$name) {
    $tag = [regex]::Match($html,'<input\b[^>]*\bname="'+[regex]::Escape($name)+'"[^>]*>', 'IgnoreCase').Value
    $v = [regex]::Match($tag,'\bvalue="([^"]*)"','IgnoreCase')
    if (-not $v.Success) { throw "Missing form field $name" }
    [System.Net.WebUtility]::HtmlDecode($v.Groups[1].Value)
}
function Post-Form([string]$path,$session,[string]$html,[hashtable]$data) {
    $data['__RequestVerificationToken'] = Field $html '__RequestVerificationToken'
    (Invoke-WebRequest -UseBasicParsing -Uri "$base$path" -WebSession $session -Method Post -Body $data -ContentType 'application/x-www-form-urlencoded' -TimeoutSec 25).Content
}
function Add-Product($session) {
    $home = Get-Page '/' $session
    $id = Field $home 'productId'
    $cart = Post-Form '/Shop/Add' $session $home @{productId=$id; quantity=1}
    Assert-True ($cart -match 'Your cart' -and $cart -match 'Checkout' -and $cart -notmatch 'Your cart is empty') 'Add product from catalog'
    $id
}
function Place-Order($session,[string]$name,[string]$phone,[string]$street,[string]$city) {
    $page = Get-Page '/Shop/Checkout' $session
    $token = Field $page 'CheckoutToken'
    $method = [regex]::Match($page,'<option\s+value="(\d+)"[^>]*>','IgnoreCase').Groups[1].Value
    if (-not $method) { throw 'No payment option' }
    $receipt = Post-Form '/Shop/Checkout' $session $page @{CheckoutToken=$token;Name=$name;Phone=$phone;Street=$street;City=$city;BuildingNumber='10';PaymentMethodId=$method}
    Assert-True ($receipt -match 'Order placed' -and $receipt -match 'Order number') 'Order confirmation after checkout'
    Assert-True ((Get-Page '/Shop/Cart' $session) -match 'Your cart is empty') 'Cart cleared after order'
}
try {
    Write-Host 'Building AstroGear...'
    & dotnet build (Join-Path $project 'online_store.csproj') 2>&1 | Tee-Object -FilePath (Join-Path $log 'build.log')
    if ($LASTEXITCODE -ne 0) { throw 'dotnet build failed; see test-results/build.log' }
    Assert-True $true 'Actual .NET build'
    $listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback,5394)
    try { $listener.Start() } catch { throw 'Port 5394 is in use. Close the existing process and rerun.' } finally { $listener.Stop() }
    $env:ASPNETCORE_ENVIRONMENT = 'Development'
    $env:DOTNET_ENVIRONMENT = 'Development'
    $env:ConnectionStrings__DefaultConnection = $connection
    $env:Database__ApplyMigrations = 'true'
    $env:Database__SeedDemoData = 'true'
    $env:Admin__Password = [Guid]::NewGuid().ToString('N')
    $proc = Start-Process -FilePath 'dotnet' -ArgumentList @('bin/Debug/net8.0/online_store.dll','--urls',$base) -WorkingDirectory $project -PassThru -RedirectStandardOutput (Join-Path $log 'server.log') -RedirectStandardError (Join-Path $log 'server-error.log')
    $guest = New-Object Microsoft.PowerShell.Commands.WebRequestSession
    $home = $null
    for ($i=0;$i -lt 45;$i++) {
        if ($proc.HasExited) { throw 'Web server exited. See test-results/server-error.log and server.log.' }
        try { $home = Get-Page '/' $guest; break } catch { Start-Sleep -Seconds 2 }
    }
    Assert-True ($home -match 'AstroGear') 'Application starts with isolated SQL test database'
    Assert-True ($home -match '15 products' -and $home -match 'Telescopes' -and $home -match 'Binoculars' -and $home -match 'Astrophotography') 'Seeded astronomy catalog'
    Assert-True ($home -match 'id="best-sellers"' -and $home -match 'No sales recorded yet') 'Honest featured fallback before sales'
    Assert-True ($home -notmatch 'category-pills' -and $home -match 'id="categoryId"') 'Single category filter'
    Assert-True ($home -match 'id="theme-toggle"' -and $home -match 'footer-grid') 'Theme toggle and expanded footer rendered'
    $arabicSession = New-Object Microsoft.PowerShell.Commands.WebRequestSession
    $english = Get-Page '/' $arabicSession
    $ar = Post-Form '/Home/Language' $arabicSession $english @{language='ar';returnUrl='/'}
    $ar = [System.Net.WebUtility]::HtmlDecode($ar)
    Assert-True ($ar -match 'lang="ar" dir="rtl"' -and $ar -match 'أضف إلى السلة' -and $ar -match 'التلسكوبات') 'Arabic storefront and RTL'
    $arFilter = [System.Net.WebUtility]::HtmlDecode((Get-Page ('/?q=' + [Uri]::EscapeDataString('بارلو')) $arabicSession))
    Assert-True ($arFilter -match 'عدسة بارلو' -and $arFilter -notmatch 'Omni XLT 120') 'Arabic search and persistent language'
    $en = Post-Form '/Home/Language' $arabicSession $arFilter @{language='en';returnUrl='/'}
    Assert-True ($en -match 'lang="en" dir="ltr"') 'Switch back to English'
    $filtered = Get-Page '/?q=Barlow' $guest
    Assert-True ($filtered -match 'Barlow' -and $filtered -notmatch 'Celestron Omni XLT 120') 'Search filters catalog'
    $id = Field $home 'productId'
    $detail = Get-Page "/Shop/Product/$id" $guest
    Assert-True ($detail -match 'Add to cart' -and $detail -match 'upload.wikimedia.org|/images/astro/') 'Product detail and real-photo reference'
    $id = Add-Product $guest
    $other = New-Object Microsoft.PowerShell.Commands.WebRequestSession
    Assert-True ((Get-Page '/Shop/Cart' $other) -match 'Your cart is empty') 'Separate session carts'
    $cart = Get-Page '/Shop/Cart' $guest
    $cart = Post-Form '/Shop/Update' $guest $cart @{productId=$id;quantity=2}
    Assert-True ($cart -match 'value="2"') 'Quantity update'
    $cart = Post-Form '/Shop/Update' $guest $cart @{productId=$id;quantity=0}
    Assert-True ($cart -match 'Your cart is empty') 'Remove product'
    $null = Add-Product $guest
    Assert-True ((Get-Page '/Shop/Checkout' $guest) -match 'Guest checkout') 'Guest checkout option'
    Place-Order $guest 'Test Guest' '01012345678' 'Guest Street' 'Cairo'
    $receipt = Get-Page '/Shop/Receipt' $guest
    $trackingCode = Field $receipt 'code'
    $expected = [DateTime]::UtcNow.Date.AddDays(5).ToString('dd MMM yyyy', [Globalization.CultureInfo]::GetCultureInfo('en-GB'))
    Assert-True ($receipt -match [regex]::Escape($expected)) 'Receipt shows five-day estimated delivery date'
    $trackingPage = Get-Page '/Tracking' $other
    $tracking = Post-Form '/Tracking/Lookup' $other $trackingPage @{code=$trackingCode}
    Assert-True ($tracking -match 'Order placed' -and $tracking -match 'Estimated delivery' -and $tracking -match [regex]::Escape($expected)) 'Guest tracks order from separate browser using private code'
    $orderId = [regex]::Match($tracking,'Order number\s*#(\d+)').Groups[1].Value
    Assert-True ($orderId -match '^\d+$') 'Tracking displays order number'
    $bad = Post-Form '/Tracking/Lookup' $other (Get-Page '/Tracking' $other) @{code='invalid'}
    Assert-True ($bad -match 'No order found') 'Invalid tracking code rejected'
    $admin = New-Object Microsoft.PowerShell.Commands.WebRequestSession
    $null = Post-Form '/Admin/Login' $admin (Get-Page '/Admin/Login' $admin) @{password=$env:Admin__Password;returnUrl='/Orders'}
    $adminPage = Get-Page "/Orders/Tracking/$orderId" $admin
    $newEta = [DateTime]::UtcNow.Date.AddDays(7)
    $null = Post-Form "/Orders/Tracking/$orderId" $admin $adminPage @{OrderId=$orderId;Status=2;EstimatedDeliveryDate=$newEta.ToString('yyyy-MM-dd')}
    $changed = Get-Page '/Tracking/GuestDetails' $other
    Assert-True ($changed -match '<h1>Shipped</h1>' -and $changed -match [regex]::Escape($newEta.ToString('dd MMM yyyy',[Globalization.CultureInfo]::GetCultureInfo('en-GB')))) 'Admin status and revised ETA visible to guest'
    $rankedHome = Get-Page '/' $guest
    Assert-True ($rankedHome -match 'Ranked by total units ordered' -and $rankedHome -notmatch 'No sales recorded yet') 'Real best sellers after an order'

    $member = New-Object Microsoft.PowerShell.Commands.WebRequestSession
    $null = Add-Product $member
    $email = "astro-$([Guid]::NewGuid().ToString('N'))@example.com"
    $reg = Get-Page '/Account/Register?returnUrl=%2FShop%2FCheckout' $member
    $memberPage = Post-Form '/Account/Register' $member $reg @{Name='Test Member';Email=$email;Password='AstroTest123!';ConfirmPassword='AstroTest123!';ReturnUrl='/Shop/Checkout'}
    Assert-True ($memberPage -match 'Logged-in checkout' -and (Field $memberPage 'Name') -eq 'Test Member') 'Register and keep existing cart'
    Place-Order $member 'Test Member' '01112345678' 'First Street' 'Cairo'
    $null = Add-Product $member
    $saved = Get-Page '/Shop/Checkout' $member
    Assert-True ((Field $saved 'Phone') -eq '01112345678' -and (Field $saved 'Street') -eq 'First Street') 'Saved delivery details prefilled'
    Place-Order $member 'Edited Recipient' '01212345678' 'Second Street' 'Giza'
    $myOrders = Get-Page '/Tracking' $member
    Assert-True ($myOrders -match 'My orders' -and ([regex]::Matches($myOrders,'View tracking')).Count -eq 2) 'Member sees exactly their two orders'
    try { $null = Get-Page "/Tracking/Details/$orderId" $member; throw 'Guest order was accessible to unrelated member' }
    catch { if (-not $_.Exception.Response -or [int]$_.Exception.Response.StatusCode -ne 404) { throw } }
    Assert-True $true 'Member cannot access another order by numeric ID'
    $home = Get-Page '/' $member
    $null = Post-Form '/Account/Logout' $member $home @{}
    $login = Get-Page '/Account/Login' $member
    $signed = Post-Form '/Account/Login' $member $login @{Email=$email;Password='AstroTest123!';ReturnUrl='/'}
    Assert-True ($signed -match 'Hi, Test Member') 'Login after logout'
    $demo = New-Object Microsoft.PowerShell.Commands.WebRequestSession
    $null = Add-Product $demo
    $demoLogin = Get-Page '/Account/Login?returnUrl=%2FShop%2FCheckout' $demo
    Assert-True ($demoLogin -match 'Continue with Google' -and $demoLogin -match 'Demo Login') 'Local demo sign-in offered'
    $chooser = Get-Page '/Account/GoogleDemo?returnUrl=%2FShop%2FCheckout' $demo
    Assert-True ($chooser -match 'Google Demo User' -and $chooser -match 'google-demo@astrostore.example' -and $chooser -notmatch 'type="password"') 'Demo account chooser requests no credentials'
    $demoCheckout = Post-Form '/Account/GoogleLogin' $demo $chooser @{returnUrl='/Shop/Checkout'}
    Assert-True ($demoCheckout -match 'Logged-in checkout' -and $demoCheckout -match 'Shared demo account' -and $demoCheckout -match 'Hi, Google Demo User') 'Demo cookie signs in as customer and preserves guest cart'
    $null = Post-Form '/Account/Logout' $demo (Get-Page '/' $demo) @{}
    $chooser = Get-Page '/Account/GoogleDemo' $demo
    $demoHome = Post-Form '/Account/GoogleLogin' $demo $chooser @{returnUrl='https://example.invalid/'}
    Assert-True ($demoHome -match 'Hi, Google Demo User') 'Repeat demo sign-in and external returnUrl ignored'
    $null = Post-Form '/Account/Logout' $demo (Get-Page '/' $demo) @{}
    Assert-True ((Get-Page '/' $demo) -notmatch 'Hi, Google Demo User') 'Demo logout clears authentication'
    try {
        $null = Invoke-WebRequest -UseBasicParsing -Uri "$base/Account/GoogleLogin" -WebSession $demo -Method Post -TimeoutSec 20
        throw 'Demo POST accepted without antiforgery token'
    } catch {
        if (-not $_.Exception.Response -or [int]$_.Exception.Response.StatusCode -ne 400) { throw }
    }
    Assert-True $true 'Demo POST requires antiforgery token'
    $sql = [System.Data.SqlClient.SqlConnection]::new($connection)
    try {
        $sql.Open()
        $cmd = $sql.CreateCommand()
        $cmd.CommandText = "SELECT COUNT(*) FROM sys.tables WHERE name IN ('Cart','CartItem','Carts','CartItems')"
        Assert-True ($cmd.ExecuteScalar() -eq 0) 'No SQL cart tables'
        $cmd.CommandText = "SELECT COUNT(*) FROM dbo.Customers WHERE Email='google-demo@astrostore.example' AND GoogleSubject='astrostore:local-google-demo:v1' AND PasswordHash IS NULL"
        Assert-True ($cmd.ExecuteScalar() -eq 1) 'Exactly one demo customer, without a password'
        $cmd.CommandText = 'SELECT COUNT(*) FROM dbo.Orders'
        Assert-True ($cmd.ExecuteScalar() -eq 3) 'Three orders persisted in SQL'
        $cmd.CommandText = "SELECT COUNT(*) FROM dbo.Orders WHERE DeliveryName='Edited Recipient' AND DeliveryPhone='01212345678'"
        Assert-True ($cmd.ExecuteScalar() -eq 1) 'Edited delivery snapshot persisted'
        $cmd.CommandText = "SELECT COUNT(DISTINCT CustomerID) FROM dbo.Orders WHERE DeliveryName IN ('Test Member','Edited Recipient')"
        Assert-True ($cmd.ExecuteScalar() -eq 1) 'Both member orders use the same customer'
    } finally { $sql.Dispose() }
    "PASSED $checks checks. Isolated test database: $db. Local Google demo included." | Set-Content (Join-Path $log 'result.txt')
    Write-Host "PASSED $checks checks. Test database: $db" -ForegroundColor Green
} catch {
    "FAILED after ${checks} checks: $_. Test database: $db" | Set-Content (Join-Path $log 'result.txt')
    Write-Host "FAILED: $_" -ForegroundColor Red
    exit 1
} finally {
    if ($proc -and -not $proc.HasExited) { Stop-Process -Id $proc.Id -Force }
    Write-Host "Logs: $log. The test database was not deleted automatically."
}
