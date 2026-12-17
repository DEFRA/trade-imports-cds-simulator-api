# Base dotnet image
FROM mcr.microsoft.com/dotnet/aspnet:11.0.1 AS base
WORKDIR /app
EXPOSE 80
EXPOSE 443

# Add curl to template.
# CDP PLATFORM HEALTHCHECK REQUIREMENT
# Remove Pebble (unused service manager in the Ubuntu base image) whose embedded
# Go stdlib is flagged as vulnerable. Not managed by dpkg, so apt can't patch it.
RUN apt update && \
    apt upgrade -y && \
    apt install curl -y && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/* && \
    rm -f /usr/bin/pebble && \
    rm -rf /var/lib/pebble

FROM mcr.microsoft.com/dotnet/sdk:11.0 AS build

WORKDIR /src

COPY .config/dotnet-tools.json .config/dotnet-tools.json
COPY .csharpierrc .csharpierrc
COPY .csharpierignore .csharpierignore

RUN dotnet tool restore

COPY src/CdsSimulator/CdsSimulator.csproj src/CdsSimulator/CdsSimulator.csproj
COPY src/CdsSimulator.BtmsClient/CdsSimulator.BtmsClient.csproj src/CdsSimulator.BtmsClient/CdsSimulator.BtmsClient.csproj
COPY tests/Testing/Testing.csproj tests/Testing/Testing.csproj
COPY tests/CdsSimulator.Tests/CdsSimulator.Tests.csproj tests/CdsSimulator.Tests/CdsSimulator.Tests.csproj
COPY tests/CdsSimulator.IntegrationTests/CdsSimulator.IntegrationTests.csproj tests/CdsSimulator.IntegrationTests/CdsSimulator.IntegrationTests.csproj
COPY tests/CdsSimulator.BtmsClient.Tests/CdsSimulator.BtmsClient.Tests.csproj tests/CdsSimulator.BtmsClient.Tests/CdsSimulator.BtmsClient.Tests.csproj
COPY Defra.TradeImportsCdsSimulatorApi.sln Defra.TradeImportsCdsSimulatorApi.sln
COPY Directory.Build.props Directory.Build.props

COPY NuGet.config NuGet.config
ARG DEFRA_NUGET_PAT

RUN dotnet restore

COPY src/CdsSimulator src/CdsSimulator
COPY src/CdsSimulator.BtmsClient src/CdsSimulator.BtmsClient
COPY tests/Testing tests/Testing
COPY tests/CdsSimulator.Tests tests/CdsSimulator.Tests
COPY tests/CdsSimulator.BtmsClient.Tests tests/CdsSimulator.BtmsClient.Tests

RUN dotnet csharpier check .

RUN dotnet build src/CdsSimulator/CdsSimulator.csproj --no-restore -c Release

RUN dotnet test --no-restore tests/CdsSimulator.Tests

FROM build AS publish

RUN dotnet publish src/CdsSimulator -c Release -o /app/publish /p:UseAppHost=false

ENV ASPNETCORE_FORWARDEDHEADERS_ENABLED=true

FROM base AS final

WORKDIR /app

COPY --from=publish /app/publish .

EXPOSE 8085
USER app
ENTRYPOINT ["dotnet", "Defra.TradeImportsCdsSimulator.dll"]
