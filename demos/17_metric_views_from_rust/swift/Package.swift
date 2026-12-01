// swift-tools-version: 6.4
import PackageDescription

let package = Package(
  name: "MetricViewsSwift",
  dependencies: [
    .package(
      url: "https://github.com/apache/spark-connect-swift.git",
      revision: "8f5014348186d37529f1e577b71a2a313f051edc"
    )
  ],
  targets: [
    .executableTarget(
      name: "MetricViewsSwift",
      dependencies: [.product(name: "SparkConnect", package: "spark-connect-swift")]
    )
  ]
)
