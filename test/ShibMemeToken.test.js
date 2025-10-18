const { expect } = require("chai");
const { ethers,deployments } = require("hardhat");

describe("ShibMemeToken", function () {     
  let owner, user1, user2, taxWallet, liquidityWallet;
  let shibMeme, taxHandler, tradingRestric, treasuryHandler, handlerManager;
  let mockUniswapRouter, mockUniswapFactory, mockUniswapPair, mockWETH;
  let shibMemeAddress,taxHandlerAddress,tradingRestricAddress,treasuryHandlerAddress,handlerManagerAddress;

  // 配置常量
  const TOTAL_SUPPLY = ethers.parseEther("1000000");
  const NAME = "ShibMeme";
  const SYMBOL = "SHIBM";
  
  // 税率配置（基点：100 = 1%）
  const BUY_TAX = 200;    // 2%
  const SELL_TAX = 300;   // 3%
  const TRANSFER_TAX = 100; // 1%
  const LIQUIDITY_FEE = 1000; // 10% of tax amount
  
  // 交易限制
  const MAX_TX_AMOUNT = ethers.parseEther("10000");
  const MAX_WALLET_AMOUNT = ethers.parseEther("50000");
  const DAILY_SELL_LIMIT = ethers.parseEther("5000");

  // 测试辅助函数
  const deployMockUniswapContracts = async (owner) => {
    // Deploy Mock WETH
    const MockWETHFactory = await ethers.getContractFactory("MockWETH");
    mockWETH = await MockWETHFactory.deploy();
    await mockWETH.waitForDeployment();
    // Deploy Mock Uniswap Pair
    const MockUniswapV2PairFactory = await ethers.getContractFactory("MockUniswapV2Pair");
    mockUniswapPair = await MockUniswapV2PairFactory.deploy();
    await mockUniswapPair.waitForDeployment();
    
    // Deploy Mock Uniswap Factory
    const MockUniswapV2FactoryFactory = await ethers.getContractFactory("MockUniswapV2Factory");
    mockUniswapFactory = await MockUniswapV2FactoryFactory.deploy(await mockUniswapPair.getAddress());
    await mockUniswapFactory.waitForDeployment();

    // Deploy Mock Uniswap Router
    const MockUniswapV2RouterFactory = await ethers.getContractFactory("MockUniswapV2Router");
    mockUniswapRouter = await MockUniswapV2RouterFactory.deploy(
      await mockUniswapFactory.getAddress(),
      await mockWETH.getAddress()
    );
    await mockUniswapRouter.waitForDeployment();
    console.log(await mockUniswapRouter.getAddress());
    return await mockUniswapRouter.getAddress();
  };

  const deployHandlerContracts = async (owner,handlerManager,uniswapRouterAddress) => {
    const TaxHandlerFactory = await ethers.getContractFactory("TaxHandler");
    const TradingRestricFactory = await ethers.getContractFactory("TradingRestric");
    const TreasuryHandlerFactory = await ethers.getContractFactory("TreasuryHandler");

    taxHandler = await TaxHandlerFactory.deploy(
      await shibMeme.getAddress(),
      BUY_TAX,
      SELL_TAX,
      TRANSFER_TAX,
      taxWallet.address
    );
    await taxHandler.waitForDeployment();
    taxHandlerAddress = await taxHandler.getAddress();

    tradingRestric = await TradingRestricFactory.deploy(
      MAX_TX_AMOUNT,
      MAX_WALLET_AMOUNT,
      DAILY_SELL_LIMIT,
      true
    );
    await tradingRestric.waitForDeployment();
    tradingRestricAddress = await tradingRestric.getAddress();

    treasuryHandler = await TreasuryHandlerFactory.deploy(
      await shibMeme.getAddress(),
      liquidityWallet.address,
      uniswapRouterAddress,
      LIQUIDITY_FEE,
      true,
      ethers.parseEther("100")
    );
    await treasuryHandler.waitForDeployment();
    treasuryHandlerAddress = await treasuryHandler.getAddress();
    
    console.log("handlerManager Address:", handlerManagerAddress);
    console.log("taxHandler Address:", taxHandlerAddress);
    await handlerManager.connect(owner).setHandlers(
      await taxHandler?.getAddress() || ethers.ZeroAddress,
      await treasuryHandler?.getAddress() || ethers.ZeroAddress,
      await tradingRestric?.getAddress() || ethers.ZeroAddress
    );
    // 授权处理器合约
    await handlerManager.connect(owner).authorizeContract(shibMemeAddress);
    await taxHandler.connect(owner).authorizeContract(handlerManagerAddress);
    await tradingRestric.connect(owner).authorizeContract(handlerManagerAddress);
    await treasuryHandler.connect(owner).authorizeContract(handlerManagerAddress);
    
    // Use the token contract to set handlers since it owns the HandlerManager
    await shibMeme.connect(owner).setTaxConfig(BUY_TAX, SELL_TAX, TRANSFER_TAX, taxWallet.address, true);
    await shibMeme.connect(owner).setTradeLimits(MAX_TX_AMOUNT, MAX_WALLET_AMOUNT, DAILY_SELL_LIMIT, true);
    await shibMeme.connect(owner).setLiquidityConfig(LIQUIDITY_FEE, liquidityWallet.address, true, ethers.parseEther("100"));
    
    // Now set the handlers through the token contract
    await shibMeme.connect(owner).setHandlerManager(handlerManagerAddress);
  };

  const setupTestEnvironment = async () => {
    [owner, user1, user2, taxWallet, liquidityWallet] = await ethers.getSigners();

    // Deploy mock Uniswap contracts first
    const uniswapRouterAddress = await deployMockUniswapContracts(owner);
    console.log("Uniswap Router Address:", uniswapRouterAddress);
    
    const HandlerManagerFactory = await ethers.getContractFactory("HandlerManager");
    handlerManager = await HandlerManagerFactory.deploy();
    await handlerManager.waitForDeployment();
    handlerManagerAddress = await handlerManager.getAddress();
    // 部署主代币合约
    const ShibMemeTokenFactory = await ethers.getContractFactory("ShibMemeToken");

    shibMeme = await ShibMemeTokenFactory.deploy(
      NAME,
      SYMBOL,
      TOTAL_SUPPLY,
      taxWallet.address,
      liquidityWallet.address,
      uniswapRouterAddress,
      handlerManagerAddress
    );
    await shibMeme.waitForDeployment();
    shibMemeAddress = await shibMeme.getAddress();
    console.log("ShibMeme Token Address:", shibMemeAddress);
    

    // 获取处理器管理器

    handlerManagerAddress = await shibMeme.handlerManager();
    console.log("Handler Manager Address:", handlerManagerAddress);

    // handlerManager = await ethers.getContractAt("HandlerManager", handlerManagerAddress);
    // console.log("Handler Manager Address:", await handlerManager.getAddress());

    // 部署处理器合约
    await deployHandlerContracts(owner,handlerManager,uniswapRouterAddress);
  };

  beforeEach(async function () {
    await setupTestEnvironment();
  });

  describe("🚀 合约部署与初始化", function () {
    it("✅ 应该正确初始化代币基本信息", async function () {
      expect(await shibMeme.owner()).to.equal(owner.address);
      expect(await shibMeme.name()).to.equal(NAME);
      expect(await shibMeme.symbol()).to.equal(SYMBOL);
    });

    it("✅ 应该正确部署处理器管理器", async function () {
      console.log("await shibMeme.handlerManager():",shibMemeAddress);
      console.log("await handlerManager.getAddress():",handlerManagerAddress);

      expect(await shibMeme.handlerManager()).to.equal(handlerManagerAddress);

      const taxHandlerAddr = await handlerManager.taxHandler();
      const treasuryHandlerAddr = await handlerManager.treasuryHandler();
      const tradingRestricAddr = await handlerManager.tradingRestric();
      
      expect(taxHandlerAddr).to.equal(taxHandlerAddress);
      expect(treasuryHandlerAddr).to.equal(treasuryHandlerAddress);
      expect(tradingRestricAddr).to.equal(tradingRestricAddress);
    });

    it("✅ 应该正确配置所有处理器参数", async function () {
      // 验证税务配置
      const taxConfig = await handlerManager.getTaxConfig();
      expect(taxConfig.buyTax).to.equal(BUY_TAX);
      expect(taxConfig.sellTax).to.equal(SELL_TAX);
      expect(taxConfig.transferTax).to.equal(TRANSFER_TAX);
      expect(taxConfig.taxWallet).to.equal(taxWallet.address);
      expect(taxConfig.taxEnabled).to.equal(true);

      // 验证交易限制配置
      const tradeLimit = await handlerManager.getTradeLimit();
      expect(tradeLimit.maxTxAmount).to.equal(MAX_TX_AMOUNT);
      expect(tradeLimit.maxWalletAmount).to.equal(MAX_WALLET_AMOUNT);
      expect(tradeLimit.dailySellLimit).to.equal(DAILY_SELL_LIMIT);
      expect(tradeLimit.limitsEnabled).to.equal(true);

      // 验证流动性配置
      const liquidityConfig = await handlerManager.getLiquidityConfig();
      expect(liquidityConfig.liquidityFee).to.equal(LIQUIDITY_FEE);
      expect(liquidityConfig.liquidityWallet).to.equal(liquidityWallet.address);
      expect(liquidityConfig.autoLiquidityEnabled).to.equal(true);
    });
  });

  describe("💧 流动性管理", function () {
    it("✅ 应该允许所有者手动添加流动性", async function () {
      const tokenAmount = ethers.parseEther("100");
      const ethAmount = ethers.parseEther("1");
      
      await shibMeme.transfer(await handlerManager.getAddress(), tokenAmount);
      
      await expect(handlerManager.addLiquidity(tokenAmount, ethAmount)).to.not.be.reverted;
    });

    it("✅ 应该允许所有者手动移除流动性", async function () {
      const liquidityAmount = ethers.parseEther("100");
      
      await expect(handlerManager.removeLiquidity(liquidityAmount)).to.not.be.reverted;
    });

    it("❌ 非所有者不能添加流动性", async function () {
      const tokenAmount = ethers.parseEther("100");
      const ethAmount = ethers.parseEther("1");
      
      await expect(handlerManager.connect(user1).addLiquidity(tokenAmount, ethAmount))
        .to.be.revertedWithCustomError(handlerManager, "OwnableUnauthorizedAccount");
    });

    it("❌ 非所有者不能移除流动性", async function () {
      const liquidityAmount = ethers.parseEther("100");
      
      await expect(handlerManager.connect(user1).removeLiquidity(liquidityAmount))
        .to.be.revertedWithCustomError(handlerManager, "OwnableUnauthorizedAccount");
    });
  });

  describe("💰 税收处理", function () {
    const TRANSFER_AMOUNT = ethers.parseEther("100");

    beforeEach(async function () {
      await shibMeme.transfer(user1.address, TRANSFER_AMOUNT);
    });

    describe("📊 税费计算", function () {
      it("✅ 应该正确计算买入税", async function () {
        const uniswapPair = await treasuryHandler.getLiquidityInfo().then(info => info.uniswapPair);
        const taxAmount = await handlerManager.calculateTax(uniswapPair, user1.address, TRANSFER_AMOUNT);
        const expectedTax = TRANSFER_AMOUNT * BigInt(BUY_TAX) / 10000n;
        
        expect(taxAmount).to.equal(expectedTax);
      });

      it("✅ 应该正确计算卖出税", async function () {
        const uniswapPair = await treasuryHandler.getLiquidityInfo().then(info => info.uniswapPair);
        const taxAmount = await handlerManager.calculateTax(user1.address, uniswapPair, TRANSFER_AMOUNT);
        const expectedTax = TRANSFER_AMOUNT * BigInt(SELL_TAX) / 10000n;
        
        expect(taxAmount).to.equal(expectedTax);
      });

      it("✅ 应该正确计算转账税", async function () {
        const taxAmount = await handlerManager.calculateTax(user1.address, user2.address, TRANSFER_AMOUNT);
        const expectedTax = TRANSFER_AMOUNT * BigInt(TRANSFER_TAX) / 10000n;
        
        expect(taxAmount).to.equal(expectedTax);
      });

      it("✅ 零金额交易应该零税费", async function () {
        const taxAmount = await handlerManager.calculateTax(user1.address, user2.address, 0);
        expect(taxAmount).to.equal(0);
      });
    });

    describe("🛡️ 免税场景", function () {
      it("✅ 白名单地址应该免税", async function () {
        await handlerManager.setWhitelist(user1.address, true);
        const uniswapPair = await treasuryHandler.getLiquidityInfo().then(info => info.uniswapPair);
        const taxAmount = await handlerManager.calculateTax(user1.address, uniswapPair, TRANSFER_AMOUNT);
        
        expect(taxAmount).to.equal(0);
      });

      it("✅ 费用排除地址应该免税", async function () {
        await handlerManager.excludeFromFee(user1.address, true);
        const uniswapPair = await treasuryHandler.getLiquidityInfo().then(info => info.uniswapPair);
        const taxAmount = await handlerManager.calculateTax(user1.address, uniswapPair, TRANSFER_AMOUNT);
        
        expect(taxAmount).to.equal(0);
      });

      it("✅ 流动性提供者应该免税", async function () {
        await handlerManager.setLiquidityProvider(user1.address, true);
        const uniswapPair = await treasuryHandler.getLiquidityInfo().then(info => info.uniswapPair);
        const taxAmount = await handlerManager.calculateTax(user1.address, uniswapPair, TRANSFER_AMOUNT);
        
        expect(taxAmount).to.equal(0);
      });

      it("✅ 所有者应该默认免税", async function () {
        const uniswapPair = await treasuryHandler.getLiquidityInfo().then(info => info.uniswapPair);
        const taxAmount = await handlerManager.calculateTax(owner.address, uniswapPair, TRANSFER_AMOUNT);
        
        expect(taxAmount).to.equal(0);
      });
    });

    describe("📤 税费分配", function () {
      it("✅ 应该正确分配税费并触发事件", async function () {
        const taxAmount = ethers.parseEther("10");
        
        await shibMeme.transfer(await shibMeme.getAddress(), taxAmount);
        await shibMeme.approve(await handlerManager.getAddress(), taxAmount);
        
        await expect(handlerManager.distributeTax(taxAmount))
          .to.emit(taxHandler, "TaxDistributed")
          .withArgs(taxAmount, taxWallet.address);
      });

      it("✅ 零税费金额不应该分配", async function () {
        await expect(handlerManager.distributeTax(0))
          .to.not.be.reverted;
      });
    });
  });

  describe("🛡️ 交易限制", function () {
    const TRANSFER_AMOUNT = ethers.parseEther("5000");

    beforeEach(async function () {
      await shibMeme.transfer(user1.address, MAX_WALLET_AMOUNT);
    });

    describe("📏 交易限额", function () {
      it("❌ 应该阻止超过单笔交易最大限额", async function () {
        const excessiveAmount = MAX_TX_AMOUNT + ethers.parseEther("1");
        
        await expect(shibMeme.connect(user1).transfer(user2.address, excessiveAmount))
          .to.be.revertedWith("Transfer amount exceeds max transaction limit");
      });

      it("✅ 应该允许等于最大限额的交易", async function () {
        await expect(shibMeme.connect(user1).transfer(user2.address, MAX_TX_AMOUNT))
          .to.not.be.reverted;
      });

      it("❌ 应该阻止超过钱包最大持有量", async function () {
        const excessiveAmount = MAX_WALLET_AMOUNT + ethers.parseEther("1");
        
        await expect(shibMeme.connect(user1).transfer(user2.address, excessiveAmount))
          .to.be.revertedWith("Transfer amount exceeds max wallet limit");
      });
    });

    describe("📅 每日卖出限制", function () {
      it("❌ 应该阻止超过每日卖出限额", async function () {
        const uniswapPair = await treasuryHandler.getLiquidityInfo().then(info => info.uniswapPair);
        const sellAmount = DAILY_SELL_LIMIT + ethers.parseEther("1");
        
        await expect(shibMeme.connect(user1).transfer(uniswapPair, sellAmount))
          .to.be.revertedWith("Daily sell limit exceeded");
      });

      it("✅ 应该允许等于每日限额的卖出", async function () {
        const uniswapPair = await treasuryHandler.getLiquidityInfo().then(info => info.uniswapPair);
        
        await expect(shibMeme.connect(user1).transfer(uniswapPair, DAILY_SELL_LIMIT))
          .to.not.be.reverted;
      });
    });

    describe("🚫 黑名单管理", function () {
      it("❌ 应该阻止黑名单地址交易", async function () {
        await handlerManager.setBlacklist(user1.address, true);
        
        await expect(shibMeme.connect(user1).transfer(user2.address, TRANSFER_AMOUNT))
          .to.be.revertedWith("Account blacklisted");
      });

      it("✅ 应该允许解除黑名单后的交易", async function () {
        await handlerManager.setBlacklist(user1.address, true);
        await handlerManager.setBlacklist(user1.address, false);
        
        await expect(shibMeme.connect(user1).transfer(user2.address, TRANSFER_AMOUNT))
          .to.not.be.reverted;
      });
    });

    describe("✅ 白名单特权", function () {
      it("✅ 应该允许白名单地址绕过所有限制", async function () {
        await handlerManager.setWhitelist(user1.address, true);
        const excessiveAmount = MAX_TX_AMOUNT + ethers.parseEther("1000");
        
        await expect(shibMeme.connect(user1).transfer(user2.address, excessiveAmount))
          .to.not.be.reverted;
      });
    });

    describe("📊 交易数据跟踪", function () {
      it("✅ 应该正确跟踪账户交易数据", async function () {
        const sellAmount = ethers.parseEther("100");
        const uniswapPair = await treasuryHandler.getLiquidityInfo().then(info => info.uniswapPair);
        
        await shibMeme.connect(user1).transfer(uniswapPair, sellAmount);
        
        const [lastSellTime, dailySellAmount, dailyTxCount, lastTxTime] = 
          await handlerManager.getAccountTradeData(user1.address);
        
        expect(dailySellAmount).to.equal(sellAmount);
        expect(dailyTxCount).to.equal(1);
        expect(lastSellTime).to.be.gt(0);
        expect(lastTxTime).to.be.gt(0);
      });
    });

    describe("⚙️ 限制开关", function () {
      it("✅ 应该允许关闭交易限制", async function () {
        await handlerManager.setTradeLimits(0, 0, 0, false);
        const excessiveAmount = MAX_TX_AMOUNT + ethers.parseEther("1000");
        
        await expect(shibMeme.connect(user1).transfer(user2.address, excessiveAmount))
          .to.not.be.reverted;
      });
    });
  });

  describe("⚙️ 配置管理", function () {
    describe("💰 税务配置", function () {
      it("✅ 应该允许所有者更新税务配置", async function () {
        const newBuyTax = 150; // 1.5%
        const newSellTax = 250; // 2.5%
        const newTransferTax = 50; // 0.5%
        const newTaxWallet = user2.address;
        
        await handlerManager.setTaxConfig(newBuyTax, newSellTax, newTransferTax, newTaxWallet, true);
        
        const taxConfig = await handlerManager.getTaxConfig();
        expect(taxConfig.buyTax).to.equal(newBuyTax);
        expect(taxConfig.sellTax).to.equal(newSellTax);
        expect(taxConfig.transferTax).to.equal(newTransferTax);
        expect(taxConfig.taxWallet).to.equal(newTaxWallet);
      });

      it("❌ 应该阻止设置过高的税率", async function () {
        const excessiveTax = 1001; // 超过10%
        
        await expect(handlerManager.setTaxConfig(excessiveTax, 100, 100, taxWallet.address, true))
          .to.be.revertedWith("Tax too high");
      });
    });

    describe("🛡️ 交易限制配置", function () {
      it("✅ 应该允许所有者更新交易限制", async function () {
        const newMaxTx = ethers.parseEther("20000");
        const newMaxWallet = ethers.parseEther("100000");
        const newDailySell = ethers.parseEther("2000");
        
        await handlerManager.setTradeLimits(newMaxTx, newMaxWallet, newDailySell, true);
        
        const tradeLimit = await handlerManager.getTradeLimit();
        expect(tradeLimit.maxTxAmount).to.equal(newMaxTx);
        expect(tradeLimit.maxWalletAmount).to.equal(newMaxWallet);
        expect(tradeLimit.dailySellLimit).to.equal(newDailySell);
      });
    });

    describe("🚫 权限控制", function () {
      it("❌ 非所有者不能更新配置", async function () {
        await expect(handlerManager.connect(user1).setTaxConfig(100, 100, 100, user1.address, true))
          .to.be.revertedWithCustomError(handlerManager, "OwnableUnauthorizedAccount");
        
        await expect(handlerManager.connect(user1).setTradeLimits(1000, 1000, 1000, true))
          .to.be.revertedWithCustomError(handlerManager, "OwnableUnauthorizedAccount");
      });
    });
  });

  describe("🚨 应急功能", function () {
    it("✅ 应该允许所有者提取意外发送的ETH", async function () {
      await owner.sendTransaction({
        to: await shibMeme.getAddress(),
        value: ethers.parseEther("1")
      });
      
      const contractBalanceBefore = await ethers.provider.getBalance(await shibMeme.getAddress());
      expect(contractBalanceBefore).to.equal(ethers.parseEther("1"));
      
      await shibMeme.emergencyWithdraw();
      
      const contractBalanceAfter = await ethers.provider.getBalance(await shibMeme.getAddress());
      expect(contractBalanceAfter).to.equal(0);
    });

    it("✅ 应该允许所有者提取意外发送的代币", async function () {
      await shibMeme.transfer(await shibMeme.getAddress(), ethers.parseEther("100"));
      
      const tokenBalanceBefore = await shibMeme.balanceOf(await shibMeme.getAddress());
      expect(tokenBalanceBefore).to.equal(ethers.parseEther("100"));
      
      await shibMeme.emergencyWithdraw();
      
      const tokenBalanceAfter = await shibMeme.balanceOf(await shibMeme.getAddress());
      expect(tokenBalanceAfter).to.equal(0);
    });

    it("❌ 非所有者不能调用应急功能", async function () {
      await expect(shibMeme.connect(user1).emergencyWithdraw())
        .to.be.revertedWithCustomError(shibMeme, "OwnableUnauthorizedAccount");
    });
  });

  describe("🔗 集成测试", function () {
    it("✅ 应该正确处理完整的交易流程（含税费和限制）", async function () {
      const transferAmount = ethers.parseEther("100");
      
      // 准备测试环境
      await shibMeme.transfer(user1.address, transferAmount * 2n);
      const uniswapPair = await treasuryHandler.getLiquidityInfo().then(info => info.uniswapPair);
      
      // 验证买入税计算
      const buyAmount = ethers.parseEther("50");
      const expectedBuyTax = buyAmount * BigInt(BUY_TAX) / 10000n;
      const actualBuyTax = await handlerManager.calculateTax(uniswapPair, user2.address, buyAmount);
      expect(actualBuyTax).to.equal(expectedBuyTax);
      
      // 验证卖出税计算
      const sellAmount = ethers.parseEther("30");
      const expectedSellTax = sellAmount * BigInt(SELL_TAX) / 10000n;
      const actualSellTax = await handlerManager.calculateTax(user1.address, uniswapPair, sellAmount);
      expect(actualSellTax).to.equal(expectedSellTax);
      
      // 验证交易执行
      const user2BalanceBefore = await shibMeme.balanceOf(user2.address);
      await expect(shibMeme.connect(user1).transfer(user2.address, transferAmount))
        .to.not.be.reverted;
      
      // 验证实际转账金额（考虑税费）
      const user2BalanceAfter = await shibMeme.balanceOf(user2.address);
      const actualTransferAmount = user2BalanceAfter - user2BalanceBefore;
      expect(actualTransferAmount).to.be.lt(transferAmount);
    });

    it("✅ 应该处理多个连续交易场景", async function () {
      const smallAmount = ethers.parseEther("10");
      await shibMeme.transfer(user1.address, smallAmount * 10n);
      
      // 执行多个小额交易
      for (let i = 0; i < 5; i++) {
        await expect(shibMeme.connect(user1).transfer(user2.address, smallAmount))
          .to.not.be.reverted;
      }
      
      // 验证交易计数
      const [, , dailyTxCount] = await handlerManager.getAccountTradeData(user1.address);
      expect(dailyTxCount).to.equal(5);
    });
  });
});
