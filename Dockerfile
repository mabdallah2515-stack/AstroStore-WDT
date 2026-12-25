FROM mcr.microsoft.com/dotnet/sdk:8.0 AS build
WORKDIR /src
COPY online_store/online_store.csproj online_store/
RUN dotnet restore online_store/online_store.csproj
COPY online_store/ online_store/
RUN dotnet publish online_store/online_store.csproj -c Release --no-restore -o /out /p:UseAppHost=false

FROM mcr.microsoft.com/dotnet/aspnet:8.0
WORKDIR /app
COPY --from=build /out .
ENV ASPNETCORE_HTTP_PORTS=8080
EXPOSE 8080
USER $APP_UID
ENTRYPOINT ["dotnet", "online_store.dll"]
